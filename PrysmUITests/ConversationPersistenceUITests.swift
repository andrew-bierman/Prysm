//
//  ConversationPersistenceUITests.swift
//  PrysmUITests
//
//  End-to-end coverage for state that must survive quitting and reopening the app.
//

import XCTest

final class ConversationPersistenceUITests: XCTestCase {

    /// Seconds to wait for a sheet, tab or control the test just asked for.
    /// Loaded macOS runners keep the app busy for several seconds after a tap.
    private static let slowRunnerTimeout: TimeInterval = 10

    /// Must match ConversationSeed.launchArgument in the app target.
    private static let seedLaunchArgument = "-uiTestSeedConversation"

    /// Must match ConversationSeed.storeLaunchArgument in the app target.
    private static let storeLaunchArgument = "-uiTestConversationStore"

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
    private func launchApp(store: String, seeded: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-hasSeenWelcome", "YES", Self.storeLaunchArgument, store]
        if seeded {
            // Also removes chats an interrupted earlier run left in the test store.
            app.launchArguments += [Self.seedLaunchArgument, "YES", "-uiTestEmptyConversationStore", "YES"]
        }
        app.launch()
        let continueAnyway = app.buttons["Continue Anyway"]
        if continueAnyway.waitForExistence(timeout: 3) {
            continueAnyway.tap()
        }
        return app
    }

    @MainActor
    private func terminate(_ app: XCUIApplication) {
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: Self.slowRunnerTimeout), "App should quit before relaunching")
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

    /// How many elements show each seeded message. Compared between launches, so the
    /// check does not depend on how many elements SwiftUI exposes for one bubble.
    @MainActor
    private func messageElementCounts(in app: XCUIApplication) -> [Int] {
        Self.seededMessages.map { text in
            app.staticTexts.matching(NSPredicate(format: "label == %@", text)).count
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
    private func openSettings(in app: XCUIApplication) {
        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: Self.slowRunnerTimeout), "Tab bar should exist on iPhone")
        let tab = tabBar.buttons["Settings"]
        XCTAssertTrue(tab.waitForExistence(timeout: Self.slowRunnerTimeout), "Settings tab should exist")
        tab.tap()
        XCTAssertTrue(
            app.navigationBars["Settings"].waitForExistence(timeout: Self.slowRunnerTimeout),
            "Settings should open"
        )
    }

    @MainActor
    private func baseInstructionsToggle(in app: XCUIApplication) -> XCUIElement {
        app.switches.matching(
            NSPredicate(format: "label CONTAINS[c] 'Use Base System Instructions'")
        ).firstMatch
    }

    /// Scrolls until the element can be tapped: down the list by default, or back up.
    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, scrollingUp: Bool = false) -> Bool {
        for _ in 0...8 {
            if element.exists && element.isHittable { return true }
            if scrollingUp {
                app.swipeDown()
            } else {
                app.swipeUp()
            }
        }
        return element.exists && element.isHittable
    }

    @MainActor
    private func waitForSwitch(_ toggle: XCUIElement, on: Bool) -> Bool {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", on ? "1" : "0"),
            object: toggle
        )
        return XCTWaiter.wait(for: [expectation], timeout: Self.slowRunnerTimeout) == .completed
    }

    @MainActor
    private func setSwitch(_ toggle: XCUIElement, on: Bool) -> Bool {
        if (toggle.value as? String) == (on ? "1" : "0") { return true }
        // In a Form the labelled switch can span the whole row, where tapping the
        // middle does nothing. Prefer the control nested inside it.
        let control = toggle.switches.firstMatch
        if control.exists {
            control.tap()
        } else {
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        }
        return waitForSwitch(toggle, on: on)
    }

    // MARK: - Conversation

    @MainActor
    func testConversationSurvivesRelaunchUntilCleared() throws {
        let seededApp = launchApp(store: "disk", seeded: true)
        assertSeededConversationVisible(in: seededApp, "Seeded message should be shown")
        let originalCounts = messageElementCounts(in: seededApp)
        XCTAssertTrue(originalCounts.allSatisfy { $0 > 0 }, "Each seeded message should be a text element: \(originalCounts)")
        terminate(seededApp)

        // Without the seed, the messages can only come from the saved conversation.
        let restoredApp = launchApp(store: "disk")
        assertSeededConversationVisible(in: restoredApp, "Message should survive a relaunch")
        XCTAssertEqual(
            messageElementCounts(in: restoredApp),
            originalCounts,
            "Each message should be restored exactly once"
        )
        XCTAssertFalse(
            restoredApp.staticTexts[Self.emptyStateSubtitle].exists,
            "Empty state should be hidden when a conversation was restored"
        )

        let moreButton = restoredApp.buttons["More"]
        XCTAssertTrue(moreButton.waitForExistence(timeout: Self.slowRunnerTimeout), "More menu button should exist")
        moreButton.tap()
        let deleteChat = restoredApp.buttons["Delete Chat"]
        XCTAssertTrue(deleteChat.waitForExistence(timeout: Self.slowRunnerTimeout), "More menu should show Delete Chat")
        XCTAssertTrue(deleteChat.isEnabled, "Delete Chat should be enabled for a restored conversation")
        deleteChat.tap()
        let alert = restoredApp.alerts["Delete Chat?"]
        XCTAssertTrue(alert.waitForExistence(timeout: Self.slowRunnerTimeout), "Delete Chat should ask for confirmation")
        alert.buttons["Delete"].tap()
        XCTAssertTrue(waitForDisappearance(of: alert), "Delete should dismiss the alert")
        assertConversationCleared(in: restoredApp, "After confirming Delete Chat")
        terminate(restoredApp)

        let clearedApp = launchApp(store: "disk")
        assertConversationCleared(in: clearedApp, "After relaunching with a cleared chat")
    }

    // MARK: - Settings

    @MainActor
    func testSettingsChangePersistsAcrossRelaunchAndResetRestoresDefaults() throws {
        let firstApp = launchApp(store: "memory")
        openSettings(in: firstApp)
        let toggle = baseInstructionsToggle(in: firstApp)
        XCTAssertTrue(reveal(toggle, in: firstApp), "Use Base System Instructions should be reachable")
        // An interrupted earlier run may have left it off; start from the default.
        XCTAssertTrue(setSwitch(toggle, on: true), "Base instructions should start on")
        XCTAssertTrue(setSwitch(toggle, on: false), "Base instructions should turn off")
        XCTAssertFalse(
            firstApp.alerts["Apply New Instructions?"].waitForExistence(timeout: 2),
            "Changing instructions with an empty chat should not ask for confirmation"
        )
        terminate(firstApp)

        let relaunchedApp = launchApp(store: "memory")
        openSettings(in: relaunchedApp)
        let restoredToggle = baseInstructionsToggle(in: relaunchedApp)
        XCTAssertTrue(reveal(restoredToggle, in: relaunchedApp), "Use Base System Instructions should be reachable")
        XCTAssertTrue(waitForSwitch(restoredToggle, on: false), "Base instructions should stay off after a relaunch")

        let resetAllSettings = relaunchedApp.buttons.matching(
            NSPredicate(format: "label CONTAINS[c] 'Reset All Settings'")
        ).firstMatch
        XCTAssertTrue(reveal(resetAllSettings, in: relaunchedApp), "Reset All Settings should be reachable")
        resetAllSettings.tap()
        let resetAlert = relaunchedApp.alerts["Reset All Settings?"]
        XCTAssertTrue(
            resetAlert.waitForExistence(timeout: Self.slowRunnerTimeout),
            "Reset All Settings should ask for confirmation"
        )
        resetAlert.buttons["Reset"].tap()
        XCTAssertTrue(waitForDisappearance(of: resetAlert), "Reset should dismiss the alert")

        XCTAssertTrue(
            reveal(restoredToggle, in: relaunchedApp, scrollingUp: true),
            "Use Base System Instructions should be reachable after resetting"
        )
        XCTAssertTrue(waitForSwitch(restoredToggle, on: true), "Reset All Settings should turn base instructions back on")
    }
}
