//
//  PrysmUITests.swift
//  PrysmUITests
//
//  Created by Andrew Bierman on 10/15/25.
//

import XCTest

final class PrysmUITests: XCTestCase {

    /// Seconds to wait for a sheet, tab or navigation bar the test just asked for.
    /// Loaded macOS runners keep the app busy for several seconds after a tap, so a
    /// 3 second wait fails there even though the UI is correct.
    private static let slowRunnerTimeout: TimeInterval = 10

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func launchApp(hasSeenWelcome: Bool) -> XCUIApplication {
        let app = XCUIApplication()
        // Keep test chats out of the user's saved conversation, and the reverse.
        app.launchArguments = [
            "-hasSeenWelcome", hasSeenWelcome ? "YES" : "NO",
            "-uiTestConversationStore", "memory"
        ]
        app.launch()
        dismissUnavailableSheetIfPresent(app)
        return app
    }

    @MainActor
    private func dismissUnavailableSheetIfPresent(_ app: XCUIApplication) {
        let continueAnyway = app.buttons["Continue Anyway"]
        if continueAnyway.waitForExistence(timeout: 3) {
            continueAnyway.tap()
        }
    }

    @MainActor
    func testLaunchAndOnboardingFlow() throws {
        let app = launchApp(hasSeenWelcome: false)

        let continueButton = app.buttons["Continue"]
        XCTAssertTrue(continueButton.waitForExistence(timeout: 5), "WelcomeView Continue button should appear")
        continueButton.tap()

        let skipButton = app.buttons["Skip"]
        XCTAssertTrue(skipButton.waitForExistence(timeout: Self.slowRunnerTimeout), "WelcomeView Skip button should appear")
        skipButton.tap()

        let messageInput = app.textViews["Message input"].exists
            ? app.textViews["Message input"]
            : app.textFields["Message input"]
        XCTAssertTrue(messageInput.waitForExistence(timeout: 5), "Chat Message input should be visible after onboarding")
    }

    @MainActor
    func testChatSubmitAndInstructionsSheet() throws {
        let app = launchApp(hasSeenWelcome: true)

        let messageInput = app.textViews["Message input"].exists
            ? app.textViews["Message input"]
            : app.textFields["Message input"]
        XCTAssertTrue(messageInput.waitForExistence(timeout: 5), "Chat Message input should exist")
        messageInput.tap()
        messageInput.typeText("Hello Prysm")

        let sendButton = app.buttons["Send message"]
        XCTAssertTrue(sendButton.waitForExistence(timeout: Self.slowRunnerTimeout))
        sendButton.tap()

        // On simulators without Apple Intelligence, Prysm surfaces an actionable Error alert.
        let errorAlert = app.alerts["Error"]
        if errorAlert.waitForExistence(timeout: 4) {
            let okButton = errorAlert.buttons["OK"]
            XCTAssertTrue(okButton.exists)
            okButton.tap()
        }

        let instructionsButton = app.buttons["Instructions"]
        XCTAssertTrue(instructionsButton.waitForExistence(timeout: Self.slowRunnerTimeout))
        instructionsButton.tap()

        XCTAssertTrue(app.navigationBars["Custom Instructions"].waitForExistence(timeout: Self.slowRunnerTimeout))
        let cancelButton = app.buttons["Cancel"]
        XCTAssertTrue(cancelButton.exists)
        cancelButton.tap()

        XCTAssertTrue(messageInput.waitForExistence(timeout: Self.slowRunnerTimeout))
    }

    @MainActor
    func testTabNavigationAssistantModelAndSettings() throws {
        let app = launchApp(hasSeenWelcome: true)

        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: 5), "Tab bar should exist on iPhone")

        // Assistant -> Examples & Instructions
        tabBar.buttons["Assistant"].tap()
        XCTAssertTrue(app.navigationBars.buttons["Examples"].waitForExistence(timeout: Self.slowRunnerTimeout))
        XCTAssertFalse(app.buttons["Tools"].exists, "Tools segment should not exist")
        XCTAssertTrue(app.navigationBars.buttons["Instructions"].waitForExistence(timeout: Self.slowRunnerTimeout))
        app.navigationBars.buttons["Instructions"].tap()
        XCTAssertTrue(app.staticTexts["Custom Instructions"].waitForExistence(timeout: Self.slowRunnerTimeout))
        app.navigationBars.buttons["Examples"].tap()

        let recipesCard = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Recipe'")).firstMatch
        if recipesCard.waitForExistence(timeout: 3) {
            recipesCard.tap()
            let closeButton = app.buttons["Close"]
            XCTAssertTrue(closeButton.waitForExistence(timeout: Self.slowRunnerTimeout))
            closeButton.tap()
        }

        // Model -> Models & Parameters
        tabBar.buttons["Model"].tap()
        XCTAssertTrue(app.navigationBars.buttons["Parameters"].waitForExistence(timeout: Self.slowRunnerTimeout))
        app.navigationBars.buttons["Parameters"].tap()
        XCTAssertTrue(app.staticTexts["Creativity"].waitForExistence(timeout: Self.slowRunnerTimeout))

        // Settings -> About & Links
        tabBar.buttons["Settings"].tap()
        // The About section sits below the fold on iPhone; scroll the settings list until it loads.
        let aboutButton = app.buttons["About Prysm AI"]
        let settingsList = app.collectionViews.firstMatch
        var scrollAttempts = 0
        while !aboutButton.waitForExistence(timeout: 1) && scrollAttempts < 5 {
            settingsList.swipeUp()
            scrollAttempts += 1
        }
        XCTAssertTrue(aboutButton.waitForExistence(timeout: Self.slowRunnerTimeout), "About button should be reachable in Settings")
        aboutButton.tap()

        let doneButton = app.buttons["Done"]
        XCTAssertTrue(doneButton.waitForExistence(timeout: Self.slowRunnerTimeout))
        doneButton.tap()

        XCTAssertTrue(app.links["Privacy Policy"].waitForExistence(timeout: Self.slowRunnerTimeout) || app.buttons["Privacy Policy"].exists)
        XCTAssertTrue(app.links["Support"].waitForExistence(timeout: Self.slowRunnerTimeout) || app.buttons["Support"].exists)
    }
}
