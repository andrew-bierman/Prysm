//
//  MacUITests.swift
//  PrysmUITests
//
//  The main flows on a Mac, end to end. Only the model is scripted. The other
//  classes look for tab bars, navigation bars and text labels, which a Mac does
//  not have: it shows sections in a sidebar, titles in the window, and exposes
//  plain text as a value.
//

#if os(macOS)
import XCTest

final class MacUITests: XCTestCase {

    /// Loaded runners keep the app busy for several seconds after a click.
    private static let slowRunnerTimeout: TimeInterval = 10

    /// Scripted answers arrive in chunks, 1.5 seconds apart.
    private static let answerTimeout: TimeInterval = 30

    /// Must match ConversationSeed.exchanges in the app target.
    private static let seededMessages = [
        "What is Prysm?",
        "Prysm is a chat app that runs entirely on your device.",
        "Does it need an account?",
        "No account, API key or server is required."
    ]

    private static let emptyStateSubtitle = "Ask anything — all responses run on-device."

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: - Helpers

    /// Launches with chats saved on disk. Unless `keepingChats`, earlier ones are replaced by the seeded chat.
    @MainActor
    private func launchApp(keepingChats: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-hasSeenWelcome", "YES", "-uiTestConversationStore", "disk", "-uiTestModel", "reply"
        ]
        if !keepingChats {
            app.launchArguments += ["-uiTestEmptyConversationStore", "YES", "-uiTestSeedConversation", "YES"]
        }
        app.launch()
        XCTAssertTrue(messageInput(in: app).waitForExistence(timeout: Self.slowRunnerTimeout), "Chat should open")
        return app
    }

    @MainActor
    private func messageInput(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == 'Message input'"))
            .firstMatch
    }

    @MainActor
    private func texts(_ text: String, in container: XCUIElement) -> XCUIElementQuery {
        container.staticTexts.matching(NSPredicate(format: "value == %@ OR label == %@", text, text))
    }

    @MainActor
    private func assertShown(
        _ text: String,
        in container: XCUIElement,
        timeout: TimeInterval = MacUITests.slowRunnerTimeout,
        _ reason: String
    ) {
        XCTAssertTrue(
            texts(text, in: container).firstMatch.waitForExistence(timeout: timeout),
            "\(reason): \(text)"
        )
    }

    @MainActor
    private func assertSeededChatShown(in app: XCUIApplication, _ reason: String) {
        for message in Self.seededMessages {
            assertShown(message, in: app, reason)
        }
    }

    /// Sends a message and waits for the whole answer.
    @MainActor
    private func ask(_ question: String, in app: XCUIApplication, expectingEarlierMessages count: Int) {
        let input = messageInput(in: app)
        input.click()
        input.typeText(question)
        XCTAssertTrue(wait(for: input, toMatch: "value == %@", question), "The input should hold the whole message")
        app.buttons["Send message"].click()
        assertShown(
            answer(to: question, earlierMessages: count),
            in: app,
            timeout: Self.answerTimeout,
            "The answer should know exactly \(count) earlier messages"
        )
        XCTAssertTrue(app.buttons["Send message"].waitForExistence(timeout: Self.slowRunnerTimeout))
    }

    /// Must match ScriptedModelService.chunks(answering:earlierMessages:).
    private func answer(to question: String, earlierMessages: Int) -> String {
        "You asked: “\(question)”. Earlier messages: \(earlierMessages)."
    }

    @MainActor
    private func wait(for element: XCUIElement, toMatch format: String, _ arguments: CVarArg...) -> Bool {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: format, argumentArray: arguments),
            object: element
        )
        return XCTWaiter.wait(for: [expectation], timeout: Self.slowRunnerTimeout) == .completed
    }

    @MainActor
    private func assertWindowTitle(_ title: String, in app: XCUIApplication) {
        XCTAssertTrue(
            app.windows.matching(NSPredicate(format: "title == %@", title)).firstMatch
                .waitForExistence(timeout: Self.slowRunnerTimeout),
            "The window should be titled \(title)"
        )
    }

    /// A sidebar row is a button named after both of its lines. Must match TabSelection.
    @MainActor
    private func openSection(_ name: String, describedAs description: String, in app: XCUIApplication) {
        let row = app.buttons["\(name), \(description)"]
        XCTAssertTrue(row.waitForExistence(timeout: Self.slowRunnerTimeout), "The sidebar should offer \(name)")
        row.click()
    }

    // MARK: - Tests

    @MainActor
    func testAnswerIsShownOnceAndSurvivesRelaunch() throws {
        let app = launchApp()
        assertSeededChatShown(in: app, "The seeded chat should be shown")
        ask("First question", in: app, expectingEarlierMessages: Self.seededMessages.count)
        let expected = answer(to: "First question", earlierMessages: Self.seededMessages.count)
        XCTAssertEqual(texts(expected, in: app).count, 1, "The answer should be shown once")

        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: Self.slowRunnerTimeout), "App should quit")
        let relaunched = launchApp(keepingChats: true)
        assertSeededChatShown(in: relaunched, "The chat should be back")
        assertShown("First question", in: relaunched, "The question should be back")
        assertShown(expected, in: relaunched, "The answer should be back")
    }

    @MainActor
    func testSidebarOpensEverySectionAndKeepsTheChat() throws {
        let app = launchApp()
        assertWindowTitle(Self.seededMessages[0], in: app)
        for (title, description) in [
            ("Assistant", "Configure AI behavior"),
            ("Model", "Choose language model"),
            ("Settings", "App preferences")
        ] {
            openSection(title, describedAs: description, in: app)
            assertWindowTitle(title, in: app)
            XCTAssertFalse(messageInput(in: app).exists, "\(title) should replace the chat")
        }
        openSection("Chat", describedAs: "Start a conversation", in: app)
        assertSeededChatShown(in: app, "The chat should still be there")
    }

    @MainActor
    func testNewChatKeepsTheOldOneWhichOpensFromChats() throws {
        let app = launchApp()
        app.buttons["New Chat"].firstMatch.click()
        assertShown(Self.emptyStateSubtitle, in: app, "New Chat should show an empty chat")
        ask("Something new", in: app, expectingEarlierMessages: 0)

        app.buttons["Chats"].firstMatch.click()
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: Self.slowRunnerTimeout), "Chats should open")
        let oldChat = sheet.descendants(matching: .any)
            .matching(NSPredicate(
                format: "value BEGINSWITH %@ OR label BEGINSWITH %@", Self.seededMessages[0], Self.seededMessages[0]
            ))
            .firstMatch
        XCTAssertTrue(oldChat.waitForExistence(timeout: Self.slowRunnerTimeout), "The old chat should be listed")
        oldChat.click()
        XCTAssertTrue(wait(for: sheet, toMatch: "exists == false"), "Opening a chat should close the list")
        assertSeededChatShown(in: app, "The old chat should open")
        XCTAssertFalse(texts("Something new", in: app).firstMatch.exists, "The new chat should not be shown")
    }

    @MainActor
    func testDeleteChatAsksFirst() throws {
        let app = launchApp()
        for button in ["Cancel", "Delete"] {
            app.menuButtons["More"].firstMatch.click()
            let delete = app.menuItems["Delete Chat"].firstMatch
            XCTAssertTrue(delete.waitForExistence(timeout: Self.slowRunnerTimeout), "More should offer Delete Chat")
            delete.click()
            let alert = app.sheets.firstMatch
            XCTAssertTrue(alert.waitForExistence(timeout: Self.slowRunnerTimeout), "Delete Chat should ask first")
            alert.buttons[button].click()
            XCTAssertTrue(wait(for: alert, toMatch: "exists == false"), "\(button) should close the question")
            if button == "Cancel" {
                assertSeededChatShown(in: app, "Cancel should keep the chat")
            }
        }
        assertShown(Self.emptyStateSubtitle, in: app, "Delete should leave an empty chat")
        XCTAssertFalse(texts(Self.seededMessages[0], in: app).firstMatch.exists, "The deleted chat should be gone")
    }
}
#endif
