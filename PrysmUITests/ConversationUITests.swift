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

    /// Opens the More menu, chooses Delete Chat and returns the confirmation alert.
    @MainActor
    private func requestDeleteChat(in app: XCUIApplication) -> XCUIElement {
        openMoreMenu(in: app)
        let deleteChat = app.buttons["Delete Chat"]
        XCTAssertTrue(deleteChat.waitForExistence(timeout: Self.slowRunnerTimeout), "More menu should show Delete Chat")
        XCTAssertTrue(deleteChat.isEnabled, "Delete Chat should be enabled when the conversation has messages")
        deleteChat.tap()
        let alert = app.alerts["Delete Chat?"]
        XCTAssertTrue(alert.waitForExistence(timeout: Self.slowRunnerTimeout), "Delete Chat should ask for confirmation")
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

        // Every assistant response can be rated; user prompts cannot.
        let helpful = app.buttons.matching(identifier: "Mark as helpful")
        let notHelpful = app.buttons.matching(identifier: "Mark as not helpful")
        XCTAssertTrue(helpful.firstMatch.waitForExistence(timeout: Self.slowRunnerTimeout), "Responses should offer a rating")
        XCTAssertEqual(helpful.count, 2, "Each seeded response should offer Mark as helpful")
        XCTAssertEqual(notHelpful.count, 2, "Each seeded response should offer Mark as not helpful")

        // Rating one response leaves the other alone, and the rating can be changed.
        helpful.firstMatch.tap()
        XCTAssertTrue(
            app.buttons["Marked as helpful"].waitForExistence(timeout: Self.slowRunnerTimeout),
            "A rating should be shown"
        )
        XCTAssertEqual(helpful.count, 1, "Only the unrated response should still offer Mark as helpful")
        notHelpful.firstMatch.tap()
        XCTAssertTrue(
            app.buttons["Marked as not helpful"].waitForExistence(timeout: Self.slowRunnerTimeout),
            "A rating should be changeable"
        )
        XCTAssertFalse(app.buttons["Marked as helpful"].exists, "The new rating should replace the old one")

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
        let deleteChat = app.buttons["Delete Chat"]
        XCTAssertTrue(deleteChat.waitForExistence(timeout: Self.slowRunnerTimeout), "More menu should show Delete Chat")
        XCTAssertTrue(deleteChat.isEnabled, "Delete Chat should be enabled when the conversation has messages")
    }

    // MARK: - Sharing

    @MainActor
    func testShareSheetShowsChatTitle() throws {
        let app = launchSeededApp()
        assertSeededConversationVisible(in: app, "Seeded message should be shown")

        openMoreMenu(in: app)
        let share = app.buttons["Share Conversation"]
        XCTAssertTrue(share.waitForExistence(timeout: Self.slowRunnerTimeout), "More menu should show Share Conversation")
        share.tap()

        let sheet = app.otherElements["ActivityListView"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 30), "The share sheet should open")
        XCTAssertTrue(
            sheet.descendants(matching: .any)
                .matching(NSPredicate(format: "label CONTAINS 'What is Prysm?'")).firstMatch
                .waitForExistence(timeout: Self.slowRunnerTimeout),
            "The share sheet should show the chat's title"
        )
    }

    // MARK: - Delete Chat

    @MainActor
    func testDeleteChatCancelKeepsConversation() throws {
        let app = launchSeededApp()
        assertSeededConversationVisible(in: app, "Seeded message should be shown")

        let alert = requestDeleteChat(in: app)
        alert.buttons["Cancel"].tap()
        XCTAssertTrue(waitForDisappearance(of: alert), "Cancel should dismiss the alert")

        assertSeededConversationVisible(in: app, "Message should remain after canceling")
        XCTAssertFalse(app.staticTexts[Self.emptyStateSubtitle].exists, "Canceling should not show the empty state")
    }

    @MainActor
    func testDeleteChatConfirmEmptiesConversation() throws {
        let app = launchSeededApp()
        assertSeededConversationVisible(in: app, "Seeded message should be shown")

        let alert = requestDeleteChat(in: app)
        alert.buttons["Delete"].tap()
        XCTAssertTrue(waitForDisappearance(of: alert), "Deleting should dismiss the alert")

        assertConversationCleared(in: app, "After confirming Delete Chat")
        XCTAssertEqual(app.buttons.matching(identifier: "Mark as helpful").count, 0, "Rating buttons should go with the messages")
    }

    // MARK: - Settings

    @MainActor
    func testSettingsDeleteAllChatsEmptiesConversation() throws {
        let app = launchSeededApp()
        assertSeededConversationVisible(in: app, "Seeded message should be shown")

        selectTab("Settings", in: app)
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: Self.slowRunnerTimeout))

        let deleteAll = app.buttons.matching(
            NSPredicate(format: "label CONTAINS[c] 'Delete All Chats'")
        ).firstMatch
        for _ in 0...8 {
            if deleteAll.exists && deleteAll.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(deleteAll.exists && deleteAll.isHittable, "Delete All Chats should be reachable")

        // Canceling leaves the conversation alone.
        deleteAll.tap()
        let alert = app.alerts["Delete All Chats?"]
        XCTAssertTrue(alert.waitForExistence(timeout: Self.slowRunnerTimeout), "Delete All Chats should ask for confirmation")
        alert.buttons["Cancel"].tap()
        XCTAssertTrue(waitForDisappearance(of: alert), "Cancel should dismiss the alert")
        selectTab("Chat", in: app)
        assertSeededConversationVisible(in: app, "Message should remain after canceling in Settings")

        // Confirming clears the chat the user returns to.
        selectTab("Settings", in: app)
        XCTAssertTrue(deleteAll.waitForExistence(timeout: Self.slowRunnerTimeout))
        deleteAll.tap()
        XCTAssertTrue(alert.waitForExistence(timeout: Self.slowRunnerTimeout))
        alert.buttons["Delete All"].tap()
        XCTAssertTrue(waitForDisappearance(of: alert), "Deleting should dismiss the alert")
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

        // Turning them back off and choosing Start New Chat shows an empty chat.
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
