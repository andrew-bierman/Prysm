//
//  RegularWidthUITests.swift
//  PrysmUITests
//
//  End-to-end coverage for the sidebar layout. Needs an iPad: every test first
//  checks that the sidebar is shown, so it fails on an iPhone instead of
//  passing against the tab bar. Left out on macOS, which cannot rotate.
//

#if os(iOS)
import XCTest

final class RegularWidthUITests: XCTestCase {

    /// Seconds to wait for a sheet, section or control the test just asked for.
    /// Loaded macOS runners keep the app busy for several seconds after a tap.
    private static let slowRunnerTimeout: TimeInterval = 10

    /// Must match ConversationSeed.exchanges in the app target.
    private static let seededMessages = [
        "What is Prysm?",
        "Prysm is a chat app that runs entirely on your device.",
        "Does it need an account?",
        "No account, API key or server is required."
    ]

    private static let emptyStateSubtitle = "Ask anything — all responses run on-device."

    /// The second line of each sidebar row, which appears nowhere else in the app.
    /// Must match TabSelection.description in the app target.
    private static let sidebarDescriptions = [
        "Chat": "Start a conversation",
        "Assistant": "Configure AI behavior",
        "Model": "Choose language model",
        "Settings": "App preferences"
    ]

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDown() async throws {
        await MainActor.run { XCUIDevice.shared.orientation = .portrait }
    }

    // MARK: - Helpers

    /// Launches in landscape, where the sidebar sits beside the detail pane.
    @MainActor
    private func launchApp(seeded: Bool = false, model script: String? = nil) throws -> XCUIApplication {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments = ["-hasSeenWelcome", "YES", "-uiTestConversationStore", "memory"]
        if seeded {
            app.launchArguments += ["-uiTestSeedConversation", "YES"]
        }
        if let script {
            app.launchArguments += ["-uiTestModel", script]
        }
        app.launch()
        let continueAnyway = app.buttons["Continue Anyway"]
        if continueAnyway.waitForExistence(timeout: 3) {
            continueAnyway.tap()
        }
        XCTAssertTrue(
            try sidebarRow("Settings", in: app).waitForExistence(timeout: Self.slowRunnerTimeout),
            "The sidebar should be shown at regular width"
        )
        XCTAssertFalse(app.tabBars.firstMatch.exists, "Regular width should not show a tab bar")
        return app
    }

    @MainActor
    private func sidebarRow(_ section: String, in app: XCUIApplication) throws -> XCUIElement {
        let description = try XCTUnwrap(Self.sidebarDescriptions[section])
        return element(containing: description, in: app)
    }

    @MainActor
    private func open(_ section: String, in app: XCUIApplication) throws {
        let row = try sidebarRow(section, in: app)
        XCTAssertTrue(row.waitForExistence(timeout: Self.slowRunnerTimeout), "\(section) should be in the sidebar")
        row.tap()
        XCTAssertTrue(
            app.navigationBars[section].waitForExistence(timeout: Self.slowRunnerTimeout),
            "\(section) should show its title in the detail pane"
        )
    }

    @MainActor
    private func element(containing text: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS[c] %@", text))
            .firstMatch
    }

    @MainActor
    private func messageInput(in app: XCUIApplication) -> XCUIElement {
        app.textViews["Message input"].exists
            ? app.textViews["Message input"]
            : app.textFields["Message input"]
    }

    @MainActor
    private func wait(for element: XCUIElement, toMatch format: String, _ arguments: CVarArg...) -> Bool {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: format, argumentArray: arguments),
            object: element
        )
        return XCTWaiter.wait(for: [expectation], timeout: Self.slowRunnerTimeout) == .completed
    }

    /// Rotates the device and waits until the app's window has the matching shape.
    @MainActor
    private func rotate(to orientation: UIDeviceOrientation, in app: XCUIApplication) -> Bool {
        XCUIDevice.shared.orientation = orientation
        let deadline = Date(timeIntervalSinceNow: Self.slowRunnerTimeout)
        repeat {
            let size = app.windows.firstMatch.frame.size
            if (size.width > size.height) == orientation.isLandscape { return true }
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.2))
        } while Date() < deadline
        return false
    }

    @MainActor
    private func assertSeededConversationVisible(in app: XCUIApplication, _ reason: String) {
        for text in Self.seededMessages {
            XCTAssertTrue(
                element(containing: text, in: app).waitForExistence(timeout: Self.slowRunnerTimeout),
                "\(reason): \(text)"
            )
        }
    }

    // MARK: - Sidebar

    @MainActor
    func testSidebarOpensEverySection() throws {
        let app = try launchApp()

        for section in ["Assistant", "Model", "Settings", "Chat"] {
            try open(section, in: app)
        }
        XCTAssertTrue(messageInput(in: app).exists, "Returning to Chat should show the message input")
    }

    // MARK: - State

    @MainActor
    func testDraftSurvivesLeavingChatAndRotationKeepsSection() throws {
        let app = try launchApp()

        let input = messageInput(in: app)
        XCTAssertTrue(input.waitForExistence(timeout: Self.slowRunnerTimeout), "Chat input should exist")
        input.tap()
        input.typeText("Hello from the sidebar")
        XCTAssertTrue(wait(for: input, toMatch: "value == %@", "Hello from the sidebar"), "The input should hold the whole message")

        try open("Model", in: app)
        XCTAssertFalse(messageInput(in: app).exists, "The detail pane should leave Chat")

        XCTAssertTrue(rotate(to: .portrait, in: app), "The window should rotate to portrait")
        XCTAssertTrue(
            app.navigationBars["Model"].waitForExistence(timeout: Self.slowRunnerTimeout),
            "Rotating should keep the open section"
        )

        XCTAssertTrue(rotate(to: .landscapeLeft, in: app), "The window should rotate back to landscape")
        XCTAssertTrue(
            app.navigationBars["Model"].waitForExistence(timeout: Self.slowRunnerTimeout),
            "Rotating back should keep the open section"
        )

        try open("Chat", in: app)
        XCTAssertTrue(
            wait(for: messageInput(in: app), toMatch: "value BEGINSWITH %@", "Hello"),
            "The draft should survive leaving Chat"
        )
    }

    @MainActor
    func testPushedSettingsScreenSurvivesRotation() throws {
        let app = try launchApp()
        try open("Settings", in: app)
        element(containing: "Generation Options", in: app).tap()
        let pushedBar = app.navigationBars["Generation Options"]
        XCTAssertTrue(pushedBar.waitForExistence(timeout: Self.slowRunnerTimeout), "Generation Options should open")

        XCTAssertTrue(rotate(to: .portrait, in: app), "The window should rotate to portrait")
        XCTAssertTrue(pushedBar.waitForExistence(timeout: Self.slowRunnerTimeout), "Rotating should keep the pushed screen")
        XCTAssertTrue(rotate(to: .landscapeLeft, in: app), "The window should rotate back to landscape")
        XCTAssertTrue(pushedBar.waitForExistence(timeout: Self.slowRunnerTimeout), "Rotating back should keep the pushed screen")
    }

    // MARK: - Wide layout

    /// Must match AdaptiveLayout in the app target.
    private static let readableWidth: CGFloat = 800
    private static let formWidth: CGFloat = 720

    @MainActor
    func testEmptyChatUsesTwoColumnsAndReadableMessageBar() throws {
        let app = try launchApp()
        let subtitle = app.staticTexts[Self.emptyStateSubtitle]
        XCTAssertTrue(subtitle.waitForExistence(timeout: Self.slowRunnerTimeout), "The empty state should be shown")
        let prompt = element(containing: "Explain quantum computing", in: app)
        XCTAssertTrue(prompt.exists, "Starter prompts should be shown")
        XCTAssertGreaterThanOrEqual(prompt.frame.minX, subtitle.frame.maxX, "Prompts should sit beside the introduction")

        let input = messageInput(in: app)
        XCTAssertTrue(input.isHittable, "Message input should be reachable")
        XCTAssertLessThanOrEqual(input.frame.width, Self.readableWidth, "The message bar should not span the pane")
    }

    @MainActor
    func testSettingsRowsStayReadableAndCentered() throws {
        let app = try launchApp()
        try open("Settings", in: app)
        let row = app.cells.containing(NSPredicate(format: "label CONTAINS 'Generation Options'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: Self.slowRunnerTimeout), "Settings should list Generation Options")
        XCTAssertLessThanOrEqual(row.frame.width, Self.formWidth + 1, "Rows should not span the pane")
        XCTAssertGreaterThan(row.frame.width, Self.formWidth / 2, "Rows should fill the readable width")
        let sidebarEdge = try sidebarRow("Settings", in: app).frame.maxX
        let leadingGap = row.frame.minX - sidebarEdge
        let trailingGap = app.windows.firstMatch.frame.maxX - row.frame.maxX
        XCTAssertGreaterThan(leadingGap, 0, "Rows should not slide under the sidebar")
        XCTAssertEqual(leadingGap, trailingGap, accuracy: 60, "Rows should be centered in the pane")
    }

    // MARK: - Conversation

    @MainActor
    func testSearchReopensOldChatWithItsContext() throws {
        let app = try launchApp(seeded: true, model: "reply")
        assertSeededConversationVisible(in: app, "Seeded message should be shown")
        app.buttons["New Chat"].tap()
        XCTAssertTrue(
            app.staticTexts[Self.emptyStateSubtitle].waitForExistence(timeout: Self.slowRunnerTimeout),
            "New Chat should show an empty chat"
        )

        app.buttons["Chats"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: Self.slowRunnerTimeout), "Chats should offer search")
        search.tap()
        search.typeText("api key")
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'What is Prysm?'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: Self.slowRunnerTimeout), "A word from an answer should find its chat")
        row.tap()
        assertSeededConversationVisible(in: app, "The whole chat should be shown again")

        let input = messageInput(in: app)
        input.tap()
        input.typeText("Next question")
        XCTAssertTrue(wait(for: input, toMatch: "value == %@", "Next question"), "The input should hold the whole message")
        app.buttons["Send message"].tap()
        // Must match ScriptedModelService.chunks(answering:earlierMessages:).
        XCTAssertTrue(
            app.staticTexts["You asked: “Next question”. Earlier messages: \(Self.seededMessages.count)."]
                .waitForExistence(timeout: 30),
            "The next answer should know the reopened chat's messages"
        )
    }

    @MainActor
    func testStopKeepsPartialAnswerInDetailPane() throws {
        let app = try launchApp(model: "hold")
        let input = messageInput(in: app)
        XCTAssertTrue(input.waitForExistence(timeout: Self.slowRunnerTimeout), "Chat input should exist")
        input.tap()
        input.typeText("First question")
        XCTAssertTrue(wait(for: input, toMatch: "value == %@", "First question"), "The input should hold the whole message")
        app.buttons["Send message"].tap()

        // Must match what ScriptedModelService sends before it holds.
        let partial = app.staticTexts["You asked: “First question”. Earlier messages:"]
        XCTAssertTrue(partial.waitForExistence(timeout: 30), "Text should arrive")
        app.buttons["Stop generating"].tap()

        XCTAssertTrue(
            app.buttons["Send message"].waitForExistence(timeout: Self.slowRunnerTimeout),
            "Send should return after stopping"
        )
        XCTAssertFalse(app.buttons["Stop generating"].exists, "Stop should leave with the answer")
        XCTAssertTrue(partial.exists, "The text that arrived should stay")
    }

    @MainActor
    func testSeededChatShowsInDetailPaneAndSettingsDeletesIt() throws {
        let app = try launchApp(seeded: true)
        assertSeededConversationVisible(in: app, "Seeded message should be shown in the detail pane")

        try open("Settings", in: app)
        let deleteAll = app.buttons.matching(
            NSPredicate(format: "label CONTAINS[c] 'Delete All Chats'")
        ).firstMatch
        for _ in 0...8 {
            if deleteAll.waitForExistence(timeout: 1) && deleteAll.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(deleteAll.exists && deleteAll.isHittable, "Delete All Chats should be reachable")

        deleteAll.tap()
        let alert = app.alerts["Delete All Chats?"]
        XCTAssertTrue(alert.waitForExistence(timeout: Self.slowRunnerTimeout), "Clearing should ask for confirmation")
        alert.buttons["Delete All"].tap()
        XCTAssertTrue(wait(for: alert, toMatch: "exists == false"), "Deleting should dismiss the alert")

        try open("Chat", in: app)
        XCTAssertTrue(
            app.staticTexts[Self.emptyStateSubtitle].waitForExistence(timeout: Self.slowRunnerTimeout),
            "Chat should be empty after deleting all chats in Settings"
        )
        for text in Self.seededMessages {
            XCTAssertFalse(element(containing: text, in: app).exists, "Message should be gone: \(text)")
        }
    }
}
#endif
