//
//  ChatAvailabilityUITests.swift
//  PrysmUITests
//
//  End-to-end checks for the chat availability guard and empty state.
//

import XCTest

final class ChatAvailabilityUITests: XCTestCase {

    /// Environment variable FoundationModels reads to simulate model availability
    /// (the same mechanism as Xcode's scheme option).
    private let availabilityOverrideKey = "FOUNDATION_MODELS_AVAILABILITY_OVERRIDE"

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func messageInput(in app: XCUIApplication) -> XCUIElement {
        app.textViews["Message input"].exists
            ? app.textViews["Message input"]
            : app.textFields["Message input"]
    }

    @MainActor
    func testUnavailableModelShowsGuidanceAndBlocksSending() throws {
        let app = XCUIApplication()
        // Keep test chats out of the user's saved conversation, and the reverse.
        app.launchArguments = ["-hasSeenWelcome", "YES", "-uiTestConversationStore", "memory"]
        app.launchEnvironment[availabilityOverrideKey] = "appleIntelligenceNotEnabled"
        app.launch()

        // Availability sheet explains the problem and lets the user continue.
        XCTAssertTrue(
            app.staticTexts["Apple Intelligence Not Available"].waitForExistence(timeout: 10),
            "Unavailable model should present the availability sheet"
        )
        app.buttons["Continue Anyway"].tap()

        // Empty state is shown with an actionable reason.
        let reasonText = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS[c] 'Apple Intelligence is turned off'")
        ).firstMatch
        XCTAssertTrue(reasonText.waitForExistence(timeout: 5), "Empty state should explain why chat is unavailable")
        XCTAssertTrue(app.staticTexts["Ask anything — all responses run on-device."].exists)

        // Sending is blocked with an actionable error instead of hanging.
        let input = messageInput(in: app)
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        input.tap()
        // The first keyboard on a new simulator took over 40 seconds to load on a CI runner.
        let focus = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "hasKeyboardFocus == true"), object: input
        )
        XCTAssertEqual(XCTWaiter.wait(for: [focus], timeout: 90), .completed, "The input should take the keyboard")
        input.typeText("Hello Prysm")
        app.buttons["Send message"].tap()

        let errorAlert = app.alerts["Error"]
        XCTAssertTrue(errorAlert.waitForExistence(timeout: 5), "Sending without a model should show an error alert")
        let alertMessage = errorAlert.staticTexts.matching(
            NSPredicate(format: "label CONTAINS[c] 'Enable Apple Intelligence'")
        ).firstMatch
        XCTAssertTrue(alertMessage.exists, "Error alert should tell the user how to fix it")
        errorAlert.buttons["OK"].tap()

        XCTAssertFalse(app.staticTexts["Thinking..."].exists, "No loading state should remain after a blocked send")
        XCTAssertTrue(app.staticTexts["Ask anything — all responses run on-device."].exists, "Empty state should remain")
    }
}
