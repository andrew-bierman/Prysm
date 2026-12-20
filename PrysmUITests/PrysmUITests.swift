//
//  PrysmUITests.swift
//  PrysmUITests
//
//  Created by Andrew Bierman on 10/15/25.
//

import XCTest

final class PrysmUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func launchApp(hasSeenWelcome: Bool) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-hasSeenWelcome", hasSeenWelcome ? "YES" : "NO"]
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
        XCTAssertTrue(skipButton.waitForExistence(timeout: 3), "WelcomeView Skip button should appear")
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
        XCTAssertTrue(sendButton.waitForExistence(timeout: 3))
        sendButton.tap()

        // On simulators without Apple Intelligence, Prysm surfaces an actionable Error alert.
        let errorAlert = app.alerts["Error"]
        if errorAlert.waitForExistence(timeout: 4) {
            let okButton = errorAlert.buttons["OK"]
            XCTAssertTrue(okButton.exists)
            okButton.tap()
        }

        let instructionsButton = app.buttons["Instructions"]
        XCTAssertTrue(instructionsButton.waitForExistence(timeout: 3))
        instructionsButton.tap()

        XCTAssertTrue(app.navigationBars["Custom Instructions"].waitForExistence(timeout: 3))
        let cancelButton = app.buttons["Cancel"]
        XCTAssertTrue(cancelButton.exists)
        cancelButton.tap()

        XCTAssertTrue(messageInput.waitForExistence(timeout: 3))
    }

    @MainActor
    func testTabNavigationAssistantModelAndSettings() throws {
        let app = launchApp(hasSeenWelcome: true)

        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: 5), "Tab bar should exist on iPhone")

        // Assistant -> Examples & Tools
        tabBar.buttons["Assistant"].tap()
        XCTAssertTrue(app.buttons["Tools"].waitForExistence(timeout: 3))
        app.buttons["Tools"].tap()
        XCTAssertTrue(app.staticTexts["Enhance Your Experience"].waitForExistence(timeout: 3))
        app.buttons["Examples"].tap()

        let recipesCard = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Recipe'")).firstMatch
        if recipesCard.waitForExistence(timeout: 3) {
            recipesCard.tap()
            let closeButton = app.buttons["Close"]
            XCTAssertTrue(closeButton.waitForExistence(timeout: 3))
            closeButton.tap()
        }

        // Model -> Models & Parameters
        tabBar.buttons["Model"].tap()
        XCTAssertTrue(app.buttons["Parameters"].waitForExistence(timeout: 3))
        app.buttons["Parameters"].tap()
        XCTAssertTrue(app.staticTexts["Creativity"].waitForExistence(timeout: 3))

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
        XCTAssertTrue(aboutButton.waitForExistence(timeout: 3), "About button should be reachable in Settings")
        aboutButton.tap()

        let doneButton = app.buttons["Done"]
        XCTAssertTrue(doneButton.waitForExistence(timeout: 3))
        doneButton.tap()

        XCTAssertTrue(app.links["Privacy Policy"].waitForExistence(timeout: 3) || app.buttons["Privacy Policy"].exists)
        XCTAssertTrue(app.links["Support"].waitForExistence(timeout: 3) || app.buttons["Support"].exists)
    }
}
