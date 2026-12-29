//
//  SavedChatsUITests.swift
//  PrysmUITests
//
//  Saved chats, end to end. Only the model is scripted.
//

import XCTest

final class SavedChatsUITests: XCTestCase {

    /// Loaded macOS runners keep the app busy for several seconds after a tap.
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

    /// The seeded chat's name is its first message.
    private static let seededTitle = "What is Prysm?"

    private static let emptyStateSubtitle = "Ask anything — all responses run on-device."

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: - Helpers

    /// Launches with chats saved on disk. Unless `keepingChats`, earlier ones are removed first.
    @MainActor
    private func launchApp(seeded: Bool = false, keepingChats: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-hasSeenWelcome", "YES", "-uiTestConversationStore", "disk", "-uiTestModel", "reply"
        ]
        if !keepingChats {
            app.launchArguments += ["-uiTestEmptyConversationStore", "YES"]
        }
        if seeded {
            app.launchArguments += ["-uiTestSeedConversation", "YES"]
        }
        app.launch()
        XCTAssertTrue(messageInput(in: app).waitForExistence(timeout: Self.slowRunnerTimeout), "Chat should open")
        return app
    }

    @MainActor
    private func relaunch(_ app: XCUIApplication) -> XCUIApplication {
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: Self.slowRunnerTimeout), "App should quit before relaunching")
        return launchApp(keepingChats: true)
    }

    @MainActor
    private func messageInput(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == 'Message input'"))
            .firstMatch
    }

    @MainActor
    private func send(_ text: String, in app: XCUIApplication, expectingEarlierMessages count: Int) {
        let input = messageInput(in: app)
        input.tap()
        input.typeText(text)
        XCTAssertTrue(waitForValue(of: input, containing: text), "The input should hold the whole message")
        app.buttons["Send message"].tap()
        // Must match ScriptedModelService.chunks(answering:earlierMessages:).
        XCTAssertTrue(
            app.staticTexts["You asked: “\(text)”. Earlier messages: \(count)."]
                .waitForExistence(timeout: Self.answerTimeout),
            "The answer should know exactly \(count) earlier messages"
        )
        XCTAssertTrue(app.buttons["Send message"].waitForExistence(timeout: Self.slowRunnerTimeout))
    }

    @MainActor
    private func startNewChat(in app: XCUIApplication) {
        app.buttons["New Chat"].tap()
        assertEmptyChat(in: app, "New Chat should show an empty chat")
    }

    @MainActor
    private func assertEmptyChat(in app: XCUIApplication, _ reason: String) {
        XCTAssertTrue(
            app.staticTexts[Self.emptyStateSubtitle].waitForExistence(timeout: Self.slowRunnerTimeout),
            reason
        )
    }

    @MainActor
    private func openChats(in app: XCUIApplication) {
        app.buttons["Chats"].tap()
        XCTAssertTrue(
            app.navigationBars["Chats"].waitForExistence(timeout: Self.slowRunnerTimeout),
            "Chats should open"
        )
    }

    @MainActor
    private func closeChats(in app: XCUIApplication) {
        app.navigationBars["Chats"].buttons["Close"].tap()
        XCTAssertTrue(waitForDisappearance(of: app.navigationBars["Chats"]), "Close should dismiss Chats")
    }

    /// A row in the Chats list. Its label is the chat's name and time, and
    /// while searching the passage that matches.
    @MainActor
    private func row(_ title: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
    }

    /// On a loaded runner, typed text can still be arriving when `typeText` returns.
    @MainActor
    private func waitForValue(of element: XCUIElement, containing text: String) -> Bool {
        wait(for: element, toMatch: "value CONTAINS %@", text)
    }

    @MainActor
    private func wait(for element: XCUIElement, toMatch format: String, _ text: String) -> Bool {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: format, text),
            object: element
        )
        return XCTWaiter.wait(for: [expectation], timeout: Self.slowRunnerTimeout) == .completed
    }

    @MainActor
    private func waitForDisappearance(of element: XCUIElement) -> Bool {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"),
            object: element
        )
        return XCTWaiter.wait(for: [expectation], timeout: Self.slowRunnerTimeout) == .completed
    }

    @MainActor
    private func assertSeededMessagesVisible(in app: XCUIApplication, _ reason: String) {
        for text in Self.seededMessages {
            XCTAssertTrue(
                app.staticTexts[text].waitForExistence(timeout: Self.slowRunnerTimeout),
                "\(reason): \(text)"
            )
        }
    }

    /// Swipes a row and asks to delete it. Returns the confirmation alert.
    @MainActor
    private func requestDelete(_ title: String, in app: XCUIApplication) -> XCUIElement {
        let row = row(title, in: app)
        XCTAssertTrue(row.waitForExistence(timeout: Self.slowRunnerTimeout), "The chat should be listed")
        row.swipeLeft()
        let delete = app.buttons["Delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: Self.slowRunnerTimeout), "Swiping should offer Delete")
        delete.tap()
        let alert = app.alerts["Delete Chat?"]
        XCTAssertTrue(alert.waitForExistence(timeout: Self.slowRunnerTimeout), "Delete should ask first")
        XCTAssertTrue(
            alert.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch.exists,
            "The alert should name the chat"
        )
        return alert
    }

    // MARK: - Opening

    @MainActor
    func testSearchReopensOldChatWithItsContext() throws {
        let app = launchApp(seeded: true)
        startNewChat(in: app)
        send("Something new", in: app, expectingEarlierMessages: 0)

        openChats(in: app)
        XCTAssertTrue(row(Self.seededTitle, in: app).waitForExistence(timeout: Self.slowRunnerTimeout))
        XCTAssertTrue(row("Something new", in: app).exists, "Both chats should be listed")
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: Self.slowRunnerTimeout), "Chats should offer search")
        search.tap()
        search.typeText("api key")
        XCTAssertTrue(waitForDisappearance(of: row("Something new", in: app)), "Search should hide other chats")
        let found = row(Self.seededTitle, in: app)
        XCTAssertTrue(
            wait(for: found, toMatch: "label CONTAINS %@", "No account, API key or server is required."),
            "The result should show the passage that matches"
        )
        found.tap()

        assertSeededMessagesVisible(in: app, "The whole chat should be shown again")
        XCTAssertFalse(app.staticTexts["Something new"].exists, "Messages of the other chat should not be shown")
        send("Next question", in: app, expectingEarlierMessages: Self.seededMessages.count)
    }

    @MainActor
    func testNewChatStaysEmptyAcrossRelaunchAndKeepsOldChat() throws {
        let app = launchApp(seeded: true)
        startNewChat(in: app)

        let relaunched = relaunch(app)
        assertEmptyChat(in: relaunched, "Relaunching should return to the empty chat")
        openChats(in: relaunched)
        let old = row(Self.seededTitle, in: relaunched)
        XCTAssertTrue(old.waitForExistence(timeout: Self.slowRunnerTimeout), "The old chat should still be listed")
        old.tap()
        assertSeededMessagesVisible(in: relaunched, "The old chat should be complete")
    }

    // MARK: - Renaming

    @MainActor
    func testNewNameSurvivesAnotherMessageAndRelaunch() throws {
        let app = launchApp(seeded: true)
        openChats(in: app)
        let seededRow = row(Self.seededTitle, in: app)
        XCTAssertTrue(seededRow.waitForExistence(timeout: Self.slowRunnerTimeout))
        seededRow.swipeLeft()
        let rename = app.buttons["Rename"]
        XCTAssertTrue(rename.waitForExistence(timeout: Self.slowRunnerTimeout), "Swiping should offer Rename")
        rename.tap()
        let alert = app.alerts["Rename Chat"]
        XCTAssertTrue(alert.waitForExistence(timeout: Self.slowRunnerTimeout), "Rename should ask for a name")
        let field = alert.textFields.firstMatch
        field.tap()
        // Added to the current name, wherever the insertion point is.
        field.typeText("Zebra")
        XCTAssertTrue(waitForValue(of: field, containing: "Zebra"), "The field should hold the whole name")
        alert.buttons["Rename"].tap()
        XCTAssertTrue(waitForDisappearance(of: alert))
        let renamed = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Zebra'")).firstMatch
        XCTAssertTrue(renamed.waitForExistence(timeout: Self.slowRunnerTimeout), "The list should show the new name")
        closeChats(in: app)

        send("Next question", in: app, expectingEarlierMessages: Self.seededMessages.count)

        let relaunched = relaunch(app)
        openChats(in: relaunched)
        XCTAssertTrue(
            relaunched.buttons.matching(NSPredicate(format: "label CONTAINS 'Zebra'")).firstMatch
                .waitForExistence(timeout: Self.slowRunnerTimeout),
            "The new name should survive a message and a relaunch"
        )
    }

    // MARK: - Deleting

    @MainActor
    func testDeleteAsksFirstAndIsPermanent() throws {
        let app = launchApp(seeded: true)
        openChats(in: app)

        var alert = requestDelete(Self.seededTitle, in: app)
        alert.buttons["Cancel"].tap()
        XCTAssertTrue(waitForDisappearance(of: alert), "Cancel should dismiss the alert")
        XCTAssertTrue(row(Self.seededTitle, in: app).exists, "Cancelling should keep the chat")

        alert = requestDelete(Self.seededTitle, in: app)
        alert.buttons["Delete"].tap()
        XCTAssertTrue(waitForDisappearance(of: alert), "Delete should dismiss the alert")
        XCTAssertTrue(
            app.staticTexts["No Saved Chats"].waitForExistence(timeout: Self.slowRunnerTimeout),
            "An empty list should say so"
        )
        closeChats(in: app)
        assertEmptyChat(in: app, "Deleting the open chat should leave an empty one")

        let relaunched = relaunch(app)
        assertEmptyChat(in: relaunched, "The chat should be gone after a relaunch")
        openChats(in: relaunched)
        XCTAssertTrue(relaunched.staticTexts["No Saved Chats"].waitForExistence(timeout: Self.slowRunnerTimeout))
    }

    @MainActor
    func testDeleteAllLeavesNothingAcrossRelaunch() throws {
        let firstLaunch = launchApp(seeded: true)
        startNewChat(in: firstLaunch)
        send("Something new", in: firstLaunch, expectingEarlierMessages: 0)

        // Both chats now come from disk. It also closes the keyboard, which covers the tab bar.
        let app = relaunch(firstLaunch)
        app.tabBars.buttons["Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: Self.slowRunnerTimeout))
        let deleteAll = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Delete All Chats'")).firstMatch
        for _ in 0...8 {
            if deleteAll.waitForExistence(timeout: 1) && deleteAll.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(deleteAll.exists && deleteAll.isHittable, "Delete All Chats should be reachable")
        deleteAll.tap()
        let alert = app.alerts["Delete All Chats?"]
        XCTAssertTrue(alert.waitForExistence(timeout: Self.slowRunnerTimeout), "Delete All should ask first")
        XCTAssertTrue(
            alert.staticTexts.matching(NSPredicate(format: "label CONTAINS '2 saved chats'")).firstMatch.exists,
            "The alert should say how many chats there are"
        )
        alert.buttons["Delete All"].tap()
        XCTAssertTrue(waitForDisappearance(of: alert), "Delete All should dismiss the alert")

        let relaunched = relaunch(app)
        assertEmptyChat(in: relaunched, "No chat should be open")
        openChats(in: relaunched)
        XCTAssertTrue(
            relaunched.staticTexts["No Saved Chats"].waitForExistence(timeout: Self.slowRunnerTimeout),
            "No chat should come back"
        )
    }

    // MARK: - Empty results

    @MainActor
    func testSearchWithoutMatchesSaysSo() throws {
        let app = launchApp(seeded: true)
        openChats(in: app)
        XCTAssertTrue(row(Self.seededTitle, in: app).waitForExistence(timeout: Self.slowRunnerTimeout))
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: Self.slowRunnerTimeout), "Chats should offer search")
        search.tap()
        search.typeText("zebra")

        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'No Results'")).firstMatch
                .waitForExistence(timeout: Self.slowRunnerTimeout),
            "A search without matches should say so"
        )
        XCTAssertFalse(app.staticTexts["No Saved Chats"].exists, "That is a different message from having no chats")
    }
}
