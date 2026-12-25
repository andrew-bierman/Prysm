//
//  ConversationUITests.swift
//  PrysmUITests
//
//  End-to-end coverage for flows that need a conversation with messages in it.
//
//  The on-device model is unavailable on CI simulators, so these tests launch the
//  app with a seeded conversation (see ConversationSeed in the app target).
//

import XCTest

final class ConversationUITests: XCTestCase {

    /// Seconds to wait for a sheet, tab or control the test just asked for.
    /// Loaded macOS runners keep the app busy for several seconds after a tap.
    private static let slowRunnerTimeout: TimeInterval = 10

    /// Must match ConversationSeed.launchArgument in the app target.
    private static let seedLaunchArgument = "-uiTestSeedConversation"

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

    @MainActor
    private func launchSeededApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-hasSeenWelcome", "YES", Self.seedLaunchArgument, "YES"]
        app.launch()
        let continueAnyway = app.buttons["Continue Anyway"]
        if continueAnyway.waitForExistence(timeout: 3) {
            continueAnyway.tap()
        }
        return app
    }

    @MainActor
    private func message(_ text: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS[c] %@", text))
            .firstMatch
    }

    @MainActor
    private func assertSeededConversationVisible(in app: XCUIApplication, _ reason: String) {
        for text in Self.seededMessages {
            XCTAssertTrue(
                message(text, in: app).waitForExistence(timeout: Self.slowRunnerTimeout),
                "\(reason): \(text)"
            )
        }
    }

    @MainActor
    private func assertConversationCleared(in app: XCUIApplication, _ reason: String) {
        XCTAssertTrue(
            app.staticTexts[Self.emptyStateSubtitle].waitForExistence(timeout: Self.slowRunnerTimeout),
            "\(reason): empty state should be shown"
        )
        for text in Self.seededMessages {
            XCTAssertFalse(message(text, in: app).exists, "\(reason): message should be gone: \(text)")
        }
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
    private func selectTab(_ name: String, in app: XCUIApplication) {
        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: Self.slowRunnerTimeout), "Tab bar should exist on iPhone")
        let tab = tabBar.buttons[name]
        XCTAssertTrue(tab.waitForExistence(timeout: Self.slowRunnerTimeout), "\(name) tab should exist")
        tab.tap()
    }

    @MainActor
    private func openMoreMenu(in app: XCUIApplication) {
        let moreButton = app.buttons["More"]
        XCTAssertTrue(moreButton.waitForExistence(timeout: Self.slowRunnerTimeout), "More menu button should exist")
        moreButton.tap()
    }

    /// Opens the More menu, chooses Clear Chat and returns the confirmation alert.
    @MainActor
    private func requestClearChat(in app: XCUIApplication) -> XCUIElement {
        openMoreMenu(in: app)
        let clearChat = app.buttons["Clear Chat"]
        XCTAssertTrue(clearChat.waitForExistence(timeout: Self.slowRunnerTimeout), "More menu should show Clear Chat")
        XCTAssertTrue(clearChat.isEnabled, "Clear Chat should be enabled when the conversation has messages")
        clearChat.tap()
        let alert = app.alerts["Clear Chat?"]
        XCTAssertTrue(alert.waitForExistence(timeout: Self.slowRunnerTimeout), "Clear Chat should ask for confirmation")
        return alert
    }

    @MainActor
    private func customInstructionsToggle(in app: XCUIApplication) -> XCUIElement {
        app.switches.matching(
            NSPredicate(format: "label CONTAINS[c] 'Enable Custom Instructions'")
        ).firstMatch
    }

    @MainActor
    private func setSwitch(_ toggle: XCUIElement, on: Bool) -> Bool {
        let expected = on ? "1" : "0"
        if (toggle.value as? String) == expected { return true }
        // In a Form the labelled switch can span the whole row, where tapping the
        // middle does nothing. Prefer the control nested inside it.
        let control = toggle.switches.firstMatch
        if control.exists {
            control.tap()
        } else {
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        }
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", expected),
            object: toggle
        )
        return XCTWaiter.wait(for: [expectation], timeout: Self.slowRunnerTimeout) == .completed
    }

    @MainActor
    private func openInstructionsSheet(in app: XCUIApplication) {
        let instructionsButton = app.buttons["Instructions"]
        XCTAssertTrue(instructionsButton.waitForExistence(timeout: Self.slowRunnerTimeout), "Instructions button should exist")
        instructionsButton.tap()
        XCTAssertTrue(
            app.navigationBars["Custom Instructions"].waitForExistence(timeout: Self.slowRunnerTimeout),
            "Instructions sheet should open"
        )
        XCTAssertTrue(
            customInstructionsToggle(in: app).waitForExistence(timeout: Self.slowRunnerTimeout),
            "Enable Custom Instructions toggle should exist"
        )
    }

    @MainActor
    private func saveInstructionsSheet(in app: XCUIApplication) {
        let saveButton = app.buttons["Save"]
        XCTAssertTrue(saveButton.waitForExistence(timeout: Self.slowRunnerTimeout))
        saveButton.tap()
        XCTAssertTrue(
            waitForDisappearance(of: app.navigationBars["Custom Instructions"]),
            "Save should dismiss the instructions sheet"
        )
    }

    // MARK: - Rendering

    @MainActor
    func testSeededConversationRendersMessagesAndActions() throws {
        let app = launchSeededApp()

        assertSeededConversationVisible(in: app, "Seeded message should be shown")
        XCTAssertFalse(
            app.staticTexts[Self.emptyStateSubtitle].exists,
            "Empty state should be hidden when the conversation has messages"
        )
        XCTAssertFalse(app.staticTexts["Thinking..."].exists, "A seeded conversation should not be loading")

        // Every assistant response offers feedback; user prompts do not.
        let thumbsUp = app.buttons.matching(identifier: "Thumbs up")
        let thumbsDown = app.buttons.matching(identifier: "Thumbs down")
        XCTAssertTrue(thumbsUp.firstMatch.waitForExistence(timeout: Self.slowRunnerTimeout), "Responses should offer thumbs up")
        XCTAssertEqual(thumbsUp.count, 2, "Each seeded response should offer thumbs up")
        XCTAssertEqual(thumbsDown.count, 2, "Each seeded response should offer thumbs down")

        // Rating one response replaces its buttons and leaves the other response alone.
        thumbsUp.firstMatch.tap()
        XCTAssertTrue(
            message("Positive feedback submitted", in: app).waitForExistence(timeout: Self.slowRunnerTimeout),
            "Thumbs up should confirm that feedback was submitted"
        )
        XCTAssertEqual(thumbsUp.count, 1, "Only the unrated response should still offer thumbs up")

        // The input stays usable alongside existing messages.
        let input = app.textViews["Message input"].exists
            ? app.textViews["Message input"]
            : app.textFields["Message input"]
        XCTAssertTrue(input.waitForExistence(timeout: Self.slowRunnerTimeout), "Chat input should exist")
        let sendButton = app.buttons["Send message"]
        XCTAssertTrue(sendButton.waitForExistence(timeout: Self.slowRunnerTimeout), "Send button should exist")
        XCTAssertFalse(sendButton.isEnabled, "Send should stay disabled until text is entered")

        // The More menu offers conversation actions once there is something to act on.
        openMoreMenu(in: app)
        let share = message("Share Conversation", in: app)
        XCTAssertTrue(share.waitForExistence(timeout: Self.slowRunnerTimeout), "More menu should show Share Conversation")
        XCTAssertTrue(share.isEnabled, "Share Conversation should be enabled when the conversation has messages")
        let clearChat = app.buttons["Clear Chat"]
        XCTAssertTrue(clearChat.waitForExistence(timeout: Self.slowRunnerTimeout), "More menu should show Clear Chat")
        XCTAssertTrue(clearChat.isEnabled, "Clear Chat should be enabled when the conversation has messages")
    }

    // MARK: - Clear Chat

    @MainActor
    func testClearChatCancelKeepsConversation() throws {
        let app = launchSeededApp()
        assertSeededConversationVisible(in: app, "Seeded message should be shown")

        let alert = requestClearChat(in: app)
        alert.buttons["Cancel"].tap()
        XCTAssertTrue(waitForDisappearance(of: alert), "Cancel should dismiss the alert")

        assertSeededConversationVisible(in: app, "Message should remain after canceling")
        XCTAssertFalse(app.staticTexts[Self.emptyStateSubtitle].exists, "Canceling should not show the empty state")
    }

    @MainActor
    func testClearChatConfirmEmptiesConversation() throws {
        let app = launchSeededApp()
        assertSeededConversationVisible(in: app, "Seeded message should be shown")

        let alert = requestClearChat(in: app)
        alert.buttons["Clear"].tap()
        XCTAssertTrue(waitForDisappearance(of: alert), "Clear should dismiss the alert")

        assertConversationCleared(in: app, "After confirming Clear Chat")
        XCTAssertEqual(app.buttons.matching(identifier: "Thumbs up").count, 0, "Feedback buttons should go with the messages")
    }

    // MARK: - Settings

    @MainActor
    func testSettingsClearHistoryEmptiesConversation() throws {
        let app = launchSeededApp()
        assertSeededConversationVisible(in: app, "Seeded message should be shown")

        selectTab("Settings", in: app)
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: Self.slowRunnerTimeout))

        let clearHistory = app.buttons.matching(
            NSPredicate(format: "label CONTAINS[c] 'Clear Conversation History'")
        ).firstMatch
        for _ in 0...8 {
            if clearHistory.exists && clearHistory.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(clearHistory.exists && clearHistory.isHittable, "Clear Conversation History should be reachable")

        // Canceling leaves the conversation alone.
        clearHistory.tap()
        let alert = app.alerts["Clear Conversation History?"]
        XCTAssertTrue(alert.waitForExistence(timeout: Self.slowRunnerTimeout), "Clear Conversation History should ask for confirmation")
        alert.buttons["Cancel"].tap()
        XCTAssertTrue(waitForDisappearance(of: alert), "Cancel should dismiss the alert")
        selectTab("Chat", in: app)
        assertSeededConversationVisible(in: app, "Message should remain after canceling in Settings")

        // Confirming clears the chat the user returns to.
        selectTab("Settings", in: app)
        XCTAssertTrue(clearHistory.waitForExistence(timeout: Self.slowRunnerTimeout))
        clearHistory.tap()
        XCTAssertTrue(alert.waitForExistence(timeout: Self.slowRunnerTimeout))
        alert.buttons["Clear"].tap()
        XCTAssertTrue(waitForDisappearance(of: alert), "Clear should dismiss the alert")
        selectTab("Chat", in: app)
        assertConversationCleared(in: app, "After clearing history in Settings")
    }

    // MARK: - Instructions

    @MainActor
    func testChangingInstructionsMidConversationAsksBeforeStartingNewChat() throws {
        let app = launchSeededApp()
        assertSeededConversationVisible(in: app, "Seeded message should be shown")

        let applyAlert = app.alerts["Apply New Instructions?"]
        let activeBanner = app.staticTexts["Custom instructions active"]

        // Start from disabled instructions even if a previous run left them on.
        if activeBanner.exists {
            openInstructionsSheet(in: app)
            XCTAssertTrue(setSwitch(customInstructionsToggle(in: app), on: false), "Custom instructions should turn off")
            saveInstructionsSheet(in: app)
            XCTAssertTrue(applyAlert.waitForExistence(timeout: Self.slowRunnerTimeout))
            applyAlert.buttons["Keep Current Chat"].tap()
            XCTAssertTrue(waitForDisappearance(of: applyAlert))
        }

        // Enabling instructions with messages on screen must ask first.
        openInstructionsSheet(in: app)
        XCTAssertTrue(setSwitch(customInstructionsToggle(in: app), on: true), "Custom instructions should turn on")
        let professionalSample = app.buttons["Professional"]
        XCTAssertTrue(professionalSample.waitForExistence(timeout: Self.slowRunnerTimeout), "Professional sample should be shown")
        if !professionalSample.isHittable { app.swipeUp() }
        professionalSample.tap()
        saveInstructionsSheet(in: app)

        XCTAssertTrue(
            applyAlert.waitForExistence(timeout: Self.slowRunnerTimeout),
            "Changing instructions mid-conversation should ask before starting a new chat"
        )
        applyAlert.buttons["Keep Current Chat"].tap()
        XCTAssertTrue(waitForDisappearance(of: applyAlert), "Keep Current Chat should dismiss the alert")
        assertSeededConversationVisible(in: app, "Keep Current Chat should keep the message")
        XCTAssertTrue(activeBanner.waitForExistence(timeout: Self.slowRunnerTimeout), "Saved instructions should show the active banner")

        // Turning them back off and choosing Start New Chat clears the conversation.
        // This also restores the disabled state for later runs.
        openInstructionsSheet(in: app)
        XCTAssertTrue(setSwitch(customInstructionsToggle(in: app), on: false), "Custom instructions should turn off")
        saveInstructionsSheet(in: app)

        XCTAssertTrue(
            applyAlert.waitForExistence(timeout: Self.slowRunnerTimeout),
            "Disabling instructions mid-conversation should ask before starting a new chat"
        )
        applyAlert.buttons["Start New Chat"].tap()
        XCTAssertTrue(waitForDisappearance(of: applyAlert), "Start New Chat should dismiss the alert")
        assertConversationCleared(in: app, "After Start New Chat")
        XCTAssertTrue(waitForDisappearance(of: activeBanner), "Disabled instructions should hide the active banner")
    }
}
