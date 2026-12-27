//
//  NativeLayoutUITests.swift
//  PrysmUITests
//
//  End-to-end coverage for the native containers: controls that belong to the
//  navigation bar, Form-based editing, and the bottom message bar.
//

import XCTest

final class NativeLayoutUITests: XCTestCase {

    /// Seconds to wait for a sheet, tab or control the test just asked for.
    /// Loaded macOS runners keep the app busy for several seconds after a tap.
    private static let slowRunnerTimeout: TimeInterval = 10

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: - Helpers

    @MainActor
    private func launchApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-hasSeenWelcome", "YES", "-uiTestConversationStore", "memory"]
        app.launch()
        let continueAnyway = app.buttons["Continue Anyway"]
        if continueAnyway.waitForExistence(timeout: 3) {
            continueAnyway.tap()
        }
        return app
    }

    @MainActor
    private func selectTab(_ name: String, in app: XCUIApplication) {
        let tab = app.tabBars.firstMatch.buttons[name]
        XCTAssertTrue(tab.waitForExistence(timeout: Self.slowRunnerTimeout), "\(name) tab should exist")
        tab.tap()
    }

    /// Selects a segment of the picker in the navigation bar.
    @MainActor
    private func selectSegment(_ name: String, in app: XCUIApplication) {
        let segment = app.navigationBars.buttons[name]
        XCTAssertTrue(
            segment.waitForExistence(timeout: Self.slowRunnerTimeout),
            "\(name) segment should be in the navigation bar"
        )
        segment.tap()
    }

    @MainActor
    private func button(containing label: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", label)).firstMatch
    }

    @MainActor
    private func wait(for element: XCUIElement, toMatch format: String, _ argument: String? = nil) -> Bool {
        let predicate = argument.map { NSPredicate(format: format, $0) } ?? NSPredicate(format: format)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        return XCTWaiter.wait(for: [expectation], timeout: Self.slowRunnerTimeout) == .completed
    }

    /// Scrolls until the element can be tapped: down the list by default, or back up.
    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, scrollingUp: Bool = false) -> Bool {
        for _ in 0...8 {
            if element.waitForExistence(timeout: 1) && element.isHittable { return true }
            if scrollingUp {
                app.swipeDown()
            } else {
                app.swipeUp()
            }
        }
        return element.exists && element.isHittable
    }

    @MainActor
    private func setSwitch(_ toggle: XCUIElement, on: Bool) -> Bool {
        let expected = on ? "1" : "0"
        if (toggle.value as? String) == expected { return true }
        // The labelled switch can span the whole row, where tapping the middle does nothing.
        let control = toggle.switches.firstMatch
        if control.exists {
            control.tap()
        } else {
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        }
        return wait(for: toggle, toMatch: "value == %@", expected)
    }

    // MARK: - Navigation bar

    @MainActor
    func testSegmentedPickersStayInNavigationBarWhileScrolling() throws {
        let app = launchApp()

        for (tab, segments) in [("Assistant", ["Examples", "Instructions"]), ("Model", ["Models", "Parameters"])] {
            selectTab(tab, in: app)
            for segment in segments {
                selectSegment(segment, in: app)
                app.swipeUp()
                for name in segments {
                    XCTAssertTrue(
                        app.navigationBars.buttons[name].isHittable,
                        "\(name) should stay reachable after scrolling \(segment)"
                    )
                }
            }
        }
    }

    // MARK: - Assistant

    @MainActor
    func testAssistantTemplateCanBeReviewedWithoutSavingEdits() throws {
        let app = launchApp()
        selectTab("Assistant", in: app)
        selectSegment("Instructions", in: app)

        let toggle = app.switches.matching(
            NSPredicate(format: "label CONTAINS[c] 'Enable Custom Instructions'")
        ).firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: Self.slowRunnerTimeout), "Instructions should show the toggle")
        // An interrupted earlier run may have left it on.
        XCTAssertTrue(setSwitch(toggle, on: false), "Custom instructions should start off")
        XCTAssertTrue(
            wait(for: app.buttons["Edit"], toMatch: "exists == false"),
            "Edit should be hidden while instructions are off"
        )

        let template = button(containing: "Brief and to the point", in: app)
        XCTAssertTrue(reveal(template, in: app), "Concise template should be reachable")
        template.tap()

        let templateText = "Keep responses brief and to the point"
        let editButton = app.buttons["Edit"]
        XCTAssertTrue(reveal(editButton, in: app, scrollingUp: true), "Choosing a template should turn instructions on")
        editButton.tap()

        let sheetBar = app.navigationBars["Custom Instructions"]
        XCTAssertTrue(sheetBar.waitForExistence(timeout: Self.slowRunnerTimeout), "Edit should open the instructions sheet")
        let editor = app.textViews["Your Instructions"]
        XCTAssertTrue(editor.waitForExistence(timeout: Self.slowRunnerTimeout), "The sheet should show the editor")
        XCTAssertTrue(wait(for: editor, toMatch: "value CONTAINS %@", templateText), "The editor should load the template")

        let sample = app.buttons["Creative"]
        XCTAssertTrue(reveal(sample, in: app), "Creative sample should be reachable")
        sample.tap()
        XCTAssertTrue(
            wait(for: editor, toMatch: "value CONTAINS %@", "Be creative and imaginative"),
            "Choosing a sample should replace the draft"
        )
        sheetBar.buttons["Cancel"].tap()
        XCTAssertTrue(wait(for: sheetBar, toMatch: "exists == false"), "Cancel should dismiss the sheet")

        let current = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", templateText)).firstMatch
        XCTAssertTrue(
            current.waitForExistence(timeout: Self.slowRunnerTimeout),
            "Canceling should keep the template as the current instructions"
        )

        // Leave instructions off for later runs.
        XCTAssertTrue(reveal(toggle, in: app, scrollingUp: true), "The toggle should be reachable")
        XCTAssertTrue(setSwitch(toggle, on: false), "Custom instructions should turn off")
        XCTAssertTrue(wait(for: editButton, toMatch: "exists == false"), "Turning instructions off should hide Edit")
    }

    @MainActor
    func testExampleGenerateNeedsPrompt() throws {
        let app = launchApp()
        selectTab("Assistant", in: app)
        selectSegment("Examples", in: app)

        let recipes = button(containing: "Recipe Ideas", in: app)
        XCTAssertTrue(recipes.waitForExistence(timeout: Self.slowRunnerTimeout), "Recipe example should be listed")
        recipes.tap()
        let sheetBar = app.navigationBars["Recipe Ideas"]
        XCTAssertTrue(sheetBar.waitForExistence(timeout: Self.slowRunnerTimeout), "Example should open in a sheet")

        let generate = app.buttons["Generate"]
        XCTAssertTrue(generate.waitForExistence(timeout: Self.slowRunnerTimeout), "Generate should be shown")
        XCTAssertFalse(generate.isEnabled, "Generate should be disabled without a prompt")

        let prompt = app.textViews.firstMatch.exists ? app.textViews.firstMatch : app.textFields.firstMatch
        XCTAssertTrue(prompt.waitForExistence(timeout: Self.slowRunnerTimeout), "Prompt field should be shown")
        prompt.tap()
        prompt.typeText("Pasta")
        XCTAssertTrue(wait(for: generate, toMatch: "isEnabled == true"), "Generate should enable once a prompt is entered")

        sheetBar.buttons["Close"].tap()
        XCTAssertTrue(wait(for: sheetBar, toMatch: "exists == false"), "Close should dismiss the example")
    }

    // MARK: - Model

    @MainActor
    func testParametersResetRestoresDefaults() throws {
        let app = launchApp()
        selectTab("Model", in: app)
        selectSegment("Parameters", in: app)

        XCTAssertTrue(
            app.staticTexts["Creativity"].waitForExistence(timeout: Self.slowRunnerTimeout),
            "Creativity section should be shown"
        )
        let creativity = app.sliders.firstMatch
        XCTAssertTrue(creativity.waitForExistence(timeout: Self.slowRunnerTimeout), "Creativity slider should be shown")

        // Reset first, so the comparison starts from the defaults whatever an earlier run left.
        resetParameters(in: app)
        XCTAssertTrue(reveal(creativity, in: app, scrollingUp: true), "Creativity slider should be reachable")
        let defaultValue = try XCTUnwrap(creativity.value as? String)

        creativity.adjust(toNormalizedSliderPosition: 1)
        // XCUITest adjusts sliders on a best effort: on a loaded runner the handle was held but not moved.
        if !wait(for: creativity, toMatch: "value != %@", defaultValue) {
            XCTContext.runActivity(named: "The first drag did not move the slider") { _ in }
            creativity.adjust(toNormalizedSliderPosition: 1)
        }
        XCTAssertTrue(wait(for: creativity, toMatch: "value != %@", defaultValue), "Dragging should change creativity")

        resetParameters(in: app)
        XCTAssertTrue(reveal(creativity, in: app, scrollingUp: true), "Creativity slider should be reachable")
        XCTAssertTrue(
            wait(for: creativity, toMatch: "value == %@", defaultValue),
            "Reset should restore the default creativity"
        )
    }

    @MainActor
    private func resetParameters(in app: XCUIApplication) {
        let resetRow = app.buttons["Reset to Defaults"]
        XCTAssertTrue(reveal(resetRow, in: app), "Reset to Defaults should be reachable")
        resetRow.tap()
        let confirm = app.buttons["Reset"]
        XCTAssertTrue(confirm.waitForExistence(timeout: Self.slowRunnerTimeout), "Reset should ask for confirmation")
        confirm.tap()
        XCTAssertTrue(wait(for: confirm, toMatch: "exists == false"), "Confirming should close the dialog")
    }

    // MARK: - Chat

    @MainActor
    func testEmptyChatStacksPromptsBelowIntroduction() throws {
        let app = launchApp()
        let subtitle = app.staticTexts["Ask anything — all responses run on-device."]
        XCTAssertTrue(subtitle.waitForExistence(timeout: Self.slowRunnerTimeout), "The empty state should be shown")
        let prompt = button(containing: "Explain quantum computing", in: app)
        XCTAssertTrue(prompt.exists, "Starter prompts should be shown")
        XCTAssertGreaterThanOrEqual(prompt.frame.minY, subtitle.frame.maxY, "A phone should keep one column")
    }

    @MainActor
    func testMessageBarStaysAboveTabBarAndKeyboard() throws {
        let app = launchApp()
        let input = app.textViews["Message input"].exists
            ? app.textViews["Message input"]
            : app.textFields["Message input"]
        XCTAssertTrue(input.waitForExistence(timeout: Self.slowRunnerTimeout), "Message input should exist")
        XCTAssertTrue(input.isHittable, "Message input should be reachable")
        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: Self.slowRunnerTimeout), "Tab bar should exist on iPhone")
        XCTAssertLessThanOrEqual(input.frame.maxY, tabBar.frame.minY + 1, "Message input should sit above the tab bar")

        input.tap()
        input.typeText("Hello")
        XCTAssertTrue(app.buttons["Send message"].isHittable, "Send should be reachable while typing")
        // Simulators using a hardware keyboard never show the software one.
        let keyboard = app.keyboards.firstMatch
        if keyboard.exists && keyboard.isHittable {
            XCTAssertLessThanOrEqual(input.frame.maxY, keyboard.frame.minY + 1, "Message input should sit above the keyboard")
        }
    }
}
