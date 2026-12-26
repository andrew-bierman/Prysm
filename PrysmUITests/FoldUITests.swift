//
//  FoldUITests.swift
//  PrysmUITests
//
//  Folds and unfolds iPhone Duo while the app runs. Needs an iPhone Duo and an
//  SDK with XCUIHinge, so it is skipped on other devices and left out by Xcode 26.
//

#if os(iOS) && compiler(>=6.4.4)
import XCTest

final class FoldUITests: XCTestCase {

    private static let slowRunnerTimeout: TimeInterval = 10
    private static let closed: CGFloat = 0
    private static let open: CGFloat = .pi

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDown() async throws {
        await MainActor.run { XCUIDevice.shared.hinge?.angle = Self.closed }
    }

    // MARK: - Helpers

    @MainActor
    private func launchFolded() throws -> (XCUIApplication, XCUIHinge) {
        let hinge = try XCTUnwrap(XCUIDevice.shared.hinge)
        hinge.angle = Self.closed
        let app = XCUIApplication()
        app.launchArguments = ["-hasSeenWelcome", "YES", "-uiTestConversationStore", "memory"]
        app.launch()
        let continueAnyway = app.buttons["Continue Anyway"]
        if continueAnyway.waitForExistence(timeout: 3) {
            continueAnyway.tap()
        }
        XCTAssertTrue(waitForLayout(unfolded: false, in: app), "The app should start on the outer display")
        return (app, hinge)
    }

    /// Waits for the window to move to the inner or outer display. The outer display is 466 points wide,
    /// the inner one at least 669. The outer display's vertical tab bar is not reported as a `tabBar`.
    @MainActor
    private func waitForLayout(unfolded: Bool, in app: XCUIApplication) -> Bool {
        let deadline = Date(timeIntervalSinceNow: Self.slowRunnerTimeout)
        repeat {
            if (app.windows.firstMatch.frame.width > 600) == unfolded { return true }
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.2))
        } while Date() < deadline
        return false
    }

    @MainActor
    private func messageInput(in app: XCUIApplication) -> XCUIElement {
        app.textViews["Message input"].exists ? app.textViews["Message input"] : app.textFields["Message input"]
    }

    // MARK: - Tests

    @MainActor
    func testDraftSectionAndPushedScreenSurviveFolding() throws {
        try XCTSkipIf(XCUIDevice.shared.hinge == nil, "Needs an iPhone Duo")
        let (app, hinge) = try launchFolded()

        let input = messageInput(in: app)
        XCTAssertTrue(input.waitForExistence(timeout: Self.slowRunnerTimeout), "Chat input should exist")
        input.tap()
        input.typeText("Half written")

        hinge.angle = Self.open
        XCTAssertTrue(waitForLayout(unfolded: true, in: app), "The app should move to the inner display")
        XCTAssertTrue(messageInput(in: app).waitForExistence(timeout: Self.slowRunnerTimeout), "Unfolding should stay on Chat")
        XCTAssertEqual(messageInput(in: app).value as? String, "Half written", "Unfolding should keep the draft")

        hinge.angle = Self.closed
        XCTAssertTrue(waitForLayout(unfolded: false, in: app), "The app should move to the outer display")
        XCTAssertEqual(messageInput(in: app).value as? String, "Half written", "Folding should keep the draft")

        app.buttons["Settings"].tap()
        let options = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Generation Options'")).firstMatch
        XCTAssertTrue(options.waitForExistence(timeout: Self.slowRunnerTimeout), "Settings should list Generation Options")
        options.tap()
        let pushedBar = app.navigationBars["Generation Options"]
        XCTAssertTrue(pushedBar.waitForExistence(timeout: Self.slowRunnerTimeout), "Generation Options should open")

        hinge.angle = Self.open
        XCTAssertTrue(waitForLayout(unfolded: true, in: app), "The app should move to the inner display")
        XCTAssertTrue(pushedBar.waitForExistence(timeout: Self.slowRunnerTimeout), "Unfolding should keep the pushed screen")

        hinge.angle = Self.closed
        XCTAssertTrue(waitForLayout(unfolded: false, in: app), "The app should move to the outer display")
        XCTAssertTrue(pushedBar.waitForExistence(timeout: Self.slowRunnerTimeout), "Folding should keep the pushed screen")
    }

    @MainActor
    func testInstructionsDraftSurvivesUnfolding() throws {
        try XCTSkipIf(XCUIDevice.shared.hinge == nil, "Needs an iPhone Duo")
        let (app, hinge) = try launchFolded()
        app.buttons["Instructions"].tap()
        let sheetBar = app.navigationBars["Custom Instructions"]
        XCTAssertTrue(sheetBar.waitForExistence(timeout: Self.slowRunnerTimeout), "The sheet should open")
        let toggle = app.switches.firstMatch
        if (toggle.value as? String) != "1" {
            toggle.switches.firstMatch.tap()
        }
        let editor = app.textViews["Your Instructions"]
        XCTAssertTrue(editor.waitForExistence(timeout: Self.slowRunnerTimeout), "The editor should show")
        editor.tap()
        editor.typeText("Unsaved words")

        hinge.angle = Self.open
        XCTAssertTrue(waitForLayout(unfolded: true, in: app), "The app should move to the inner display")
        XCTAssertTrue(sheetBar.waitForExistence(timeout: Self.slowRunnerTimeout), "Unfolding should keep the sheet")
        XCTAssertTrue(editor.waitForExistence(timeout: Self.slowRunnerTimeout), "Unfolding should keep the editor")
        XCTAssertTrue((editor.value as? String)?.contains("Unsaved words") == true, "Unfolding should keep unsaved text")
        sheetBar.buttons["Cancel"].tap()
    }

    @MainActor
    func testExamplePromptSurvivesUnfolding() throws {
        try XCTSkipIf(XCUIDevice.shared.hinge == nil, "Needs an iPhone Duo")
        let (app, hinge) = try launchFolded()
        app.buttons["Assistant"].tap()
        let recipes = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Recipe Ideas'")).firstMatch
        XCTAssertTrue(recipes.waitForExistence(timeout: Self.slowRunnerTimeout), "Recipe example should be listed")
        recipes.tap()
        let sheetBar = app.navigationBars["Recipe Ideas"]
        XCTAssertTrue(sheetBar.waitForExistence(timeout: Self.slowRunnerTimeout), "The example should open")
        let field = { app.textViews.firstMatch.exists ? app.textViews.firstMatch : app.textFields.firstMatch }
        field().tap()
        field().typeText("Pasta")

        hinge.angle = Self.open
        XCTAssertTrue(waitForLayout(unfolded: true, in: app), "The app should move to the inner display")
        XCTAssertTrue(sheetBar.waitForExistence(timeout: Self.slowRunnerTimeout), "Unfolding should keep the sheet")
        XCTAssertTrue(app.buttons["Generate"].isEnabled, "Unfolding should keep the prompt")
        sheetBar.buttons["Close"].tap()
    }
}
#endif
