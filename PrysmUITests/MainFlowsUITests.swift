//
//  MainFlowsUITests.swift
//  PrysmUITests
//
//  End-to-end coverage for the main user flows.
//

import XCTest

final class MainFlowsUITests: XCTestCase {

    /// Seconds to wait for a sheet, tab or control the test just asked for.
    /// Loaded macOS runners keep the app busy for several seconds after a tap, so a
    /// 3 second wait fails there even though the UI is correct.
    private static let slowRunnerTimeout: TimeInterval = 10

    /// Environment variable FoundationModels reads to simulate model availability.
    private let availabilityOverrideKey = "FOUNDATION_MODELS_AVAILABILITY_OVERRIDE"

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: - Helpers

    @MainActor
    private func launchApp(hasSeenWelcome: Bool = true, modelUnavailable: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        // Keep test chats out of the user's saved conversation, and the reverse.
        app.launchArguments = [
            "-hasSeenWelcome", hasSeenWelcome ? "YES" : "NO",
            "-uiTestConversationStore", "memory"
        ]
        if modelUnavailable {
            app.launchEnvironment[availabilityOverrideKey] = "appleIntelligenceNotEnabled"
        }
        app.launch()
        if modelUnavailable {
            let sheetTitle = app.staticTexts["Apple Intelligence Not Available"]
            XCTAssertTrue(
                sheetTitle.waitForExistence(timeout: Self.slowRunnerTimeout),
                "Unavailable model should present the availability sheet"
            )
            let continueAnyway = app.buttons["Continue Anyway"]
            XCTAssertTrue(continueAnyway.waitForExistence(timeout: Self.slowRunnerTimeout))
            continueAnyway.tap()
            XCTAssertTrue(
                waitForDisappearance(of: sheetTitle, timeout: Self.slowRunnerTimeout),
                "Availability sheet should dismiss"
            )
        } else {
            dismissUnavailableSheetIfPresent(app)
        }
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
    private func messageInput(in app: XCUIApplication) -> XCUIElement {
        app.textViews["Message input"].exists
            ? app.textViews["Message input"]
            : app.textFields["Message input"]
    }

    @MainActor
    private func selectTab(_ name: String, in app: XCUIApplication) {
        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: Self.slowRunnerTimeout), "Tab bar should exist on iPhone")
        let tab = tabBar.buttons[name]
        XCTAssertTrue(tab.waitForExistence(timeout: Self.slowRunnerTimeout), "\(name) tab should exist")
        tab.tap()

        // Loaded runners can swallow the first tap right after launch if the tab bar is still settling.
        let selected = NSPredicate(format: "isSelected == true")
        if XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: selected, object: tab)], timeout: 3) != .completed {
            XCTContext.runActivity(named: "The first tap on \(name) had no effect") { _ in }
            tab.tap()
            XCTAssertTrue(
                XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: selected, object: tab)], timeout: Self.slowRunnerTimeout) == .completed,
                "\(name) tab should become selected"
            )
        }
    }

    @MainActor
    private func waitForDisappearance(of element: XCUIElement, timeout: TimeInterval) -> Bool {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"),
            object: element
        )
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }

    @MainActor
    private func element(containing label: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS[c] %@", label))
            .firstMatch
    }

    @MainActor
    private func button(containing label: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", label)).firstMatch
    }

    @MainActor
    private func staticText(containing text: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
    }

    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, maxSwipes: Int = 8) -> Bool {
        for _ in 0...maxSwipes {
            // Wait briefly so a screen that is still being presented is not scrolled past.
            if element.waitForExistence(timeout: 1) && element.isHittable { return true }
            app.swipeUp()
        }
        return element.exists && element.isHittable
    }

    @MainActor
    private func setSwitch(_ toggle: XCUIElement, on: Bool, timeout: TimeInterval) -> Bool {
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
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }

    /// The instructions editor inside the Custom Instructions sheet.
    @MainActor
    private func instructionsEditor(in app: XCUIApplication) -> XCUIElement {
        app.textViews["Your Instructions"]
    }

    @MainActor
    private func waitForValue(of element: XCUIElement, containing text: String) -> Bool {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value CONTAINS %@", text),
            object: element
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
    }

    @MainActor
    private func saveAndDismissInstructionsSheet(in app: XCUIApplication) {
        let saveButton = app.buttons["Save"]
        XCTAssertTrue(saveButton.waitForExistence(timeout: Self.slowRunnerTimeout))
        saveButton.tap()
        XCTAssertTrue(
            waitForDisappearance(of: app.navigationBars["Custom Instructions"], timeout: Self.slowRunnerTimeout),
            "Save should dismiss the instructions sheet"
        )
    }

    // MARK: - Onboarding

    @MainActor
    func testOnboardingFullWalkEndsOnChat() throws {
        let app = launchApp(hasSeenWelcome: false)

        let continueButton = app.buttons["Continue"]
        XCTAssertTrue(continueButton.waitForExistence(timeout: Self.slowRunnerTimeout), "WelcomeView Continue button should appear")
        XCTAssertTrue(app.buttons["Skip"].waitForExistence(timeout: Self.slowRunnerTimeout), "WelcomeView Skip button should appear")

        for pageTitle in ["Smart Conversations", "Creative Tools", "Privacy First"] {
            continueButton.tap()
            XCTAssertTrue(
                app.staticTexts[pageTitle].waitForExistence(timeout: Self.slowRunnerTimeout),
                "Onboarding should advance to \(pageTitle)"
            )
        }

        let getStartedButton = app.buttons["Get Started"]
        XCTAssertTrue(getStartedButton.waitForExistence(timeout: Self.slowRunnerTimeout), "Last onboarding page should show Get Started")
        XCTAssertTrue(
            waitForDisappearance(of: continueButton, timeout: Self.slowRunnerTimeout),
            "Continue should be replaced by Get Started on the last page"
        )
        XCTAssertTrue(
            waitForDisappearance(of: app.buttons["Skip"], timeout: Self.slowRunnerTimeout),
            "There is nothing left to skip on the last page"
        )
        getStartedButton.tap()

        XCTAssertTrue(
            messageInput(in: app).waitForExistence(timeout: Self.slowRunnerTimeout),
            "Chat input should be visible after onboarding"
        )
    }

    @MainActor
    func testOnboardingSkipEndsOnChat() throws {
        let app = launchApp(hasSeenWelcome: false)

        let continueButton = app.buttons["Continue"]
        XCTAssertTrue(continueButton.waitForExistence(timeout: Self.slowRunnerTimeout), "WelcomeView Continue button should appear")
        let skipButton = app.buttons["Skip"]
        XCTAssertTrue(skipButton.waitForExistence(timeout: Self.slowRunnerTimeout), "WelcomeView Skip button should appear")
        skipButton.tap()

        XCTAssertTrue(
            messageInput(in: app).waitForExistence(timeout: Self.slowRunnerTimeout),
            "Chat input should be visible after skipping onboarding"
        )
        XCTAssertTrue(
            waitForDisappearance(of: continueButton, timeout: Self.slowRunnerTimeout),
            "Welcome should be dismissed after skipping"
        )
    }

    @MainActor
    func testOnboardingFollowsUnavailableModelSheet() throws {
        let app = launchApp(hasSeenWelcome: false, modelUnavailable: true)

        let skipButton = app.buttons["Skip"]
        XCTAssertTrue(
            skipButton.waitForExistence(timeout: Self.slowRunnerTimeout),
            "Onboarding should follow the availability sheet"
        )
        skipButton.tap()
        XCTAssertTrue(
            messageInput(in: app).waitForExistence(timeout: Self.slowRunnerTimeout),
            "Chat input should be visible after skipping onboarding"
        )
    }

    // MARK: - Chat

    @MainActor
    func testChatEmptyStateShowsStarterPromptsAndSends() throws {
        let app = launchApp(modelUnavailable: true)

        XCTAssertTrue(app.navigationBars["Chat"].waitForExistence(timeout: Self.slowRunnerTimeout), "Chat navigation bar should exist")
        XCTAssertTrue(app.staticTexts["Prysm AI"].waitForExistence(timeout: Self.slowRunnerTimeout), "Empty state should show the app title")
        XCTAssertTrue(
            app.staticTexts["Ask anything — all responses run on-device."].waitForExistence(timeout: Self.slowRunnerTimeout),
            "Empty state should show the subtitle"
        )

        let prompts = [
            "Explain quantum computing in simple terms",
            "Write a concise 3-step morning routine",
            "Help me brainstorm weekend project ideas"
        ]
        let starterButtons = prompts.map { button(containing: $0, in: app) }
        for (prompt, starter) in zip(prompts, starterButtons) {
            XCTAssertTrue(starter.waitForExistence(timeout: Self.slowRunnerTimeout), "Starter prompt should be shown: \(prompt)")
            XCTAssertTrue(starter.isHittable, "Starter prompt should be tappable: \(prompt)")
        }

        // Starter prompts send immediately rather than filling the input.
        starterButtons[1].tap()
        let errorAlert = app.alerts["Error"]
        XCTAssertTrue(
            errorAlert.waitForExistence(timeout: Self.slowRunnerTimeout),
            "Tapping a starter prompt should attempt to send a message"
        )
        errorAlert.buttons["OK"].tap()
        XCTAssertTrue(waitForDisappearance(of: errorAlert, timeout: Self.slowRunnerTimeout), "OK should dismiss the error alert")
        XCTAssertTrue(
            app.staticTexts["Ask anything — all responses run on-device."].waitForExistence(timeout: Self.slowRunnerTimeout),
            "Empty state should remain after a blocked starter prompt"
        )
        let promptKept = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", prompts[1]),
            object: messageInput(in: app)
        )
        XCTAssertEqual(
            XCTWaiter.wait(for: [promptKept], timeout: Self.slowRunnerTimeout),
            .completed,
            "A blocked starter prompt should be kept in the message field"
        )
    }

    @MainActor
    func testChatSendWithUnavailableModelShowsErrorAndRecovers() throws {
        let app = launchApp(modelUnavailable: true)

        let input = messageInput(in: app)
        XCTAssertTrue(input.waitForExistence(timeout: Self.slowRunnerTimeout), "Chat input should exist")
        input.tap()
        input.typeText("Hello Prysm")

        let sendButton = app.buttons["Send message"]
        XCTAssertTrue(sendButton.waitForExistence(timeout: Self.slowRunnerTimeout), "Send button should exist")
        XCTAssertTrue(sendButton.isEnabled, "Send button should enable once text is entered")
        sendButton.tap()

        let errorAlert = app.alerts["Error"]
        XCTAssertTrue(errorAlert.waitForExistence(timeout: Self.slowRunnerTimeout), "Sending without a model should show an error alert")
        let guidance = errorAlert.staticTexts.matching(
            NSPredicate(format: "label CONTAINS[c] 'Enable Apple Intelligence'")
        ).firstMatch
        XCTAssertTrue(guidance.waitForExistence(timeout: Self.slowRunnerTimeout), "Error alert should tell the user how to fix it")
        errorAlert.buttons["OK"].tap()
        XCTAssertTrue(waitForDisappearance(of: errorAlert, timeout: Self.slowRunnerTimeout), "OK should dismiss the error alert")

        XCTAssertFalse(app.staticTexts["Thinking..."].exists, "No loading state should remain after a blocked send")
        XCTAssertTrue(
            app.staticTexts["Ask anything — all responses run on-device."].exists,
            "Empty state should remain after a blocked send"
        )

        // The unsent message goes back into the field so it can be retried.
        // Only the first word is compared because autocorrect may change "Prysm".
        let draftRestored = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value BEGINSWITH %@", "Hello"),
            object: messageInput(in: app)
        )
        XCTAssertEqual(
            XCTWaiter.wait(for: [draftRestored], timeout: Self.slowRunnerTimeout),
            .completed,
            "A blocked send should keep the typed message"
        )
        XCTAssertTrue(sendButton.isEnabled, "Send should be enabled so the kept message can be retried")
    }

    @MainActor
    func testChatMoreMenuOpensAndCloses() throws {
        let app = launchApp()
        let emptyStateSubtitle = app.staticTexts["Ask anything — all responses run on-device."]
        XCTAssertTrue(emptyStateSubtitle.waitForExistence(timeout: Self.slowRunnerTimeout), "Conversation should start empty")

        let moreButton = app.buttons["More"]
        XCTAssertTrue(moreButton.waitForExistence(timeout: Self.slowRunnerTimeout), "More menu button should exist in the chat toolbar")
        moreButton.tap()

        // Delete Chat's enabled state on an empty conversation depends on PR #71, and
        // disabled menu actions are not exposed through XCUITest, so only assert that
        // the action is present and never require tapping it to dismiss the menu.
        let deleteChat = app.buttons["Delete Chat"]
        XCTAssertTrue(deleteChat.waitForExistence(timeout: Self.slowRunnerTimeout), "More menu should show Delete Chat")
        let showTokenCount = app.buttons["Show Token Count"]
        XCTAssertTrue(showTokenCount.waitForExistence(timeout: Self.slowRunnerTimeout), "More menu should show Show Token Count")
        XCTAssertTrue(showTokenCount.isEnabled, "Show Token Count should be enabled")

        showTokenCount.tap()
        XCTAssertTrue(waitForDisappearance(of: deleteChat, timeout: Self.slowRunnerTimeout), "Choosing a menu item should close the menu")

        moreButton.tap()
        let hideTokenCount = app.buttons["Hide Token Count"]
        XCTAssertTrue(hideTokenCount.waitForExistence(timeout: Self.slowRunnerTimeout), "Menu should reflect the toggled token count option")
        hideTokenCount.tap()
        XCTAssertTrue(waitForDisappearance(of: hideTokenCount, timeout: Self.slowRunnerTimeout), "Choosing the token count toggle should close the menu")

        moreButton.tap()
        XCTAssertTrue(showTokenCount.waitForExistence(timeout: Self.slowRunnerTimeout), "Menu should flip back to Show Token Count")
        XCTAssertTrue(deleteChat.waitForExistence(timeout: Self.slowRunnerTimeout), "Reopening the menu should show Delete Chat again")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75)).tap()
        XCTAssertTrue(waitForDisappearance(of: deleteChat, timeout: Self.slowRunnerTimeout), "Tapping outside should close the menu")
        XCTAssertTrue(emptyStateSubtitle.waitForExistence(timeout: Self.slowRunnerTimeout), "Dismissing the menu should leave the empty state intact")
    }

    @MainActor
    func testChatInstructionsSheetSavesAndCancels() throws {
        let app = launchApp()
        XCTAssertTrue(messageInput(in: app).waitForExistence(timeout: Self.slowRunnerTimeout), "Chat input should exist")

        // Start from a clean, disabled state even if a previous run left data behind.
        openInstructionsSheet(in: app)
        let toggle = app.switches.matching(
            NSPredicate(format: "label CONTAINS[c] 'Enable Custom Instructions'")
        ).firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: Self.slowRunnerTimeout), "Enable Custom Instructions toggle should exist")
        XCTAssertTrue(setSwitch(toggle, on: false, timeout: Self.slowRunnerTimeout), "Custom instructions should be turned off")
        saveAndDismissInstructionsSheet(in: app)
        XCTAssertFalse(app.staticTexts["Custom instructions active"].exists, "Disabled instructions should not show the active banner")

        // Enable, edit, and save.
        openInstructionsSheet(in: app)
        let editToggle = app.switches.matching(
            NSPredicate(format: "label CONTAINS[c] 'Enable Custom Instructions'")
        ).firstMatch
        XCTAssertTrue(editToggle.waitForExistence(timeout: Self.slowRunnerTimeout))
        XCTAssertTrue(setSwitch(editToggle, on: true, timeout: Self.slowRunnerTimeout), "Custom instructions should be turned on")
        XCTAssertTrue(app.staticTexts["Your Instructions"].waitForExistence(timeout: Self.slowRunnerTimeout), "Editor should appear when enabled")

        let editor = instructionsEditor(in: app)
        XCTAssertTrue(editor.waitForExistence(timeout: Self.slowRunnerTimeout), "Instructions text editor should exist")
        let professionalSample = app.buttons["Professional"]
        XCTAssertTrue(reveal(professionalSample, in: app), "Professional sample should be reachable")
        professionalSample.tap()
        XCTAssertTrue(
            waitForValue(of: editor, containing: "Please provide clear, professional responses"),
            "Choosing a sample should fill the editor"
        )

        editor.tap()
        editor.typeText(" Always be brief.")
        XCTAssertTrue(
            waitForValue(of: editor, containing: "Always be brief."),
            "Editor should keep typed instructions"
        )
        saveAndDismissInstructionsSheet(in: app)

        let activeBanner = app.staticTexts["Custom instructions active"]
        XCTAssertTrue(activeBanner.waitForExistence(timeout: Self.slowRunnerTimeout), "Saving enabled instructions should show the active banner")

        // Edit again and cancel: the cancelled text must not persist.
        openInstructionsSheet(in: app)
        XCTAssertTrue(app.staticTexts["Your Instructions"].waitForExistence(timeout: Self.slowRunnerTimeout), "Saved instructions should be loaded")
        let creativeSample = app.buttons["Creative"]
        XCTAssertTrue(reveal(creativeSample, in: app), "Creative sample should be reachable")
        creativeSample.tap()
        XCTAssertTrue(
            waitForValue(of: editor, containing: "Be creative and imaginative"),
            "Editor should show the edit before canceling"
        )
        let cancelButton = app.buttons["Cancel"]
        XCTAssertTrue(cancelButton.waitForExistence(timeout: Self.slowRunnerTimeout))
        cancelButton.tap()
        XCTAssertTrue(
            waitForDisappearance(of: app.navigationBars["Custom Instructions"], timeout: Self.slowRunnerTimeout),
            "Cancel should dismiss the instructions sheet"
        )
        XCTAssertTrue(activeBanner.exists, "Canceling an edit keeps the previously saved enabled state")

        openInstructionsSheet(in: app)
        XCTAssertTrue(app.staticTexts["Your Instructions"].waitForExistence(timeout: Self.slowRunnerTimeout), "Saved instructions should be loaded")
        XCTAssertTrue(
            waitForValue(of: editor, containing: "Always be brief."),
            "Reopening should show the previously saved instructions"
        )
        XCTAssertFalse(
            (editor.value as? String ?? "").contains("Be creative and imaginative"),
            "Cancelled edits must not be saved"
        )

        // Restore a clean, disabled state for later runs.
        let finalToggle = app.switches.matching(
            NSPredicate(format: "label CONTAINS[c] 'Enable Custom Instructions'")
        ).firstMatch
        XCTAssertTrue(finalToggle.waitForExistence(timeout: Self.slowRunnerTimeout))
        XCTAssertTrue(setSwitch(finalToggle, on: false, timeout: Self.slowRunnerTimeout))
        saveAndDismissInstructionsSheet(in: app)
        XCTAssertTrue(
            waitForDisappearance(of: activeBanner, timeout: Self.slowRunnerTimeout),
            "Disabling instructions and saving should hide the active banner"
        )
    }

    // MARK: - Assistant

    @MainActor
    func testAssistantExamplesAndInstructionsSegments() throws {
        let app = launchApp()
        selectTab("Assistant", in: app)

        XCTAssertTrue(
            app.navigationBars["Assistant"].waitForExistence(timeout: Self.slowRunnerTimeout),
            "Assistant navigation bar should exist"
        )
        XCTAssertTrue(
            app.navigationBars.buttons["Examples"].waitForExistence(timeout: Self.slowRunnerTimeout),
            "Examples segment should exist"
        )
        XCTAssertTrue(
            app.navigationBars.buttons["Instructions"].waitForExistence(timeout: Self.slowRunnerTimeout),
            "Instructions segment should exist"
        )
        XCTAssertFalse(app.buttons["Tools"].exists, "Tools segment should not exist")

        XCTAssertTrue(
            app.staticTexts["Explore AI Capabilities"].waitForExistence(timeout: Self.slowRunnerTimeout),
            "Examples segment should render"
        )
        for card in ["Recipe Ideas", "Book Finder", "Travel Planner"] {
            let cardButton = button(containing: card, in: app)
            XCTAssertTrue(reveal(cardButton, in: app), "Example should be reachable: \(card)")
        }

        let recipeCard = button(containing: "Recipe Ideas", in: app)
        recipeCard.tap()
        XCTAssertTrue(
            app.navigationBars["Recipe Ideas"].waitForExistence(timeout: Self.slowRunnerTimeout),
            "Example sheet should open"
        )
        XCTAssertTrue(app.staticTexts["What would you like?"].waitForExistence(timeout: Self.slowRunnerTimeout))
        let closeButton = app.buttons["Close"]
        XCTAssertTrue(closeButton.waitForExistence(timeout: Self.slowRunnerTimeout))
        closeButton.tap()
        XCTAssertTrue(
            waitForDisappearance(of: app.navigationBars["Recipe Ideas"], timeout: Self.slowRunnerTimeout),
            "Example sheet should close"
        )

        let instructionsSegment = app.navigationBars.buttons["Instructions"]
        instructionsSegment.tap()
        XCTAssertTrue(
            app.staticTexts["Custom Instructions"].waitForExistence(timeout: Self.slowRunnerTimeout),
            "Instructions segment should render"
        )
        XCTAssertFalse(
            staticText(containing: "Tools are saved for future use", in: app).exists,
            "Coming-soon tools banner should not exist"
        )
    }

    // MARK: - Model

    @MainActor
    func testModelAndParametersSegmentsRender() throws {
        let app = launchApp()
        selectTab("Model", in: app)

        XCTAssertTrue(app.navigationBars["Model"].waitForExistence(timeout: Self.slowRunnerTimeout))
        let modelsSegment = app.navigationBars.buttons["Models"]
        let parametersSegment = app.navigationBars.buttons["Parameters"]
        XCTAssertTrue(modelsSegment.waitForExistence(timeout: Self.slowRunnerTimeout), "Models segment should exist")
        XCTAssertTrue(parametersSegment.waitForExistence(timeout: Self.slowRunnerTimeout), "Parameters segment should exist")

        parametersSegment.tap()
        XCTAssertTrue(
            app.staticTexts["Creativity"].waitForExistence(timeout: Self.slowRunnerTimeout),
            "Parameters segment should show the creativity control"
        )
        XCTAssertTrue(app.sliders.firstMatch.waitForExistence(timeout: Self.slowRunnerTimeout), "Parameters segment should show sliders")

        modelsSegment.tap()
        XCTAssertTrue(
            waitForDisappearance(of: app.staticTexts["Creativity"], timeout: Self.slowRunnerTimeout),
            "Switching back to Models should replace the Parameters content"
        )
    }

    // MARK: - Settings

    @MainActor
    func testSettingsControlsAlertsAboutAndLinks() throws {
        let app = launchApp()
        selectTab("Settings", in: app)
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: Self.slowRunnerTimeout))

        for picker in ["Theme", "Accent Color", "Font Size"] {
            XCTAssertTrue(
                element(containing: picker, in: app).waitForExistence(timeout: Self.slowRunnerTimeout),
                "Settings should show the \(picker) picker"
            )
        }
        let baseInstructionsToggle = app.switches.matching(
            NSPredicate(format: "label CONTAINS[c] 'Use Base System Instructions'")
        ).firstMatch
        XCTAssertTrue(
            reveal(baseInstructionsToggle, in: app),
            "Settings should show the Use Base System Instructions toggle"
        )

        let generationOptions = button(containing: "Generation Options", in: app)
        XCTAssertTrue(reveal(generationOptions, in: app), "Generation Options should be reachable")
        generationOptions.tap()
        XCTAssertTrue(
            app.navigationBars["Generation Options"].waitForExistence(timeout: Self.slowRunnerTimeout),
            "Generation Options should open"
        )
        XCTAssertTrue(app.staticTexts["Creativity"].waitForExistence(timeout: Self.slowRunnerTimeout), "Generation Options should show its sliders section")
        XCTAssertTrue(app.sliders.firstMatch.waitForExistence(timeout: Self.slowRunnerTimeout), "Generation Options should show sliders")
        app.navigationBars["Generation Options"].buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: Self.slowRunnerTimeout), "Back should return to Settings")

        let deleteAll = button(containing: "Delete All Chats", in: app)
        XCTAssertTrue(reveal(deleteAll, in: app), "Delete All Chats should be reachable")
        XCTAssertFalse(deleteAll.isEnabled, "Delete All Chats should be disabled when there are none")

        let resetAllSettings = button(containing: "Reset All Settings", in: app)
        XCTAssertTrue(reveal(resetAllSettings, in: app), "Reset All Settings should be reachable")
        resetAllSettings.tap()
        let resetAlert = app.alerts["Reset All Settings?"]
        XCTAssertTrue(resetAlert.waitForExistence(timeout: Self.slowRunnerTimeout), "Reset All Settings should ask for confirmation")
        resetAlert.buttons["Cancel"].tap()
        XCTAssertTrue(waitForDisappearance(of: resetAlert, timeout: Self.slowRunnerTimeout), "Cancel should dismiss the reset alert")

        let aboutButton = button(containing: "About Prysm AI", in: app)
        XCTAssertTrue(reveal(aboutButton, in: app), "About Prysm AI should be reachable")
        aboutButton.tap()
        XCTAssertTrue(app.navigationBars["About"].waitForExistence(timeout: Self.slowRunnerTimeout), "About sheet should open")
        let doneButton = app.buttons["Done"]
        XCTAssertTrue(doneButton.waitForExistence(timeout: Self.slowRunnerTimeout))
        doneButton.tap()
        XCTAssertTrue(waitForDisappearance(of: app.navigationBars["About"], timeout: Self.slowRunnerTimeout), "Done should close the About sheet")

        for linkTitle in ["Support", "Privacy Policy", "Terms of Service"] {
            let link = app.links.matching(NSPredicate(format: "label CONTAINS[c] %@", linkTitle)).firstMatch
            let fallbackButton = button(containing: linkTitle, in: app)
            for _ in 0...8 {
                if (link.exists && link.isHittable) || (fallbackButton.exists && fallbackButton.isHittable) { break }
                app.swipeUp()
            }
            XCTAssertTrue(
                (link.exists && link.isHittable) || (fallbackButton.exists && fallbackButton.isHittable),
                "\(linkTitle) link should be reachable in the About section"
            )
        }
    }

    // MARK: - Cross-tab state

    @MainActor
    func testCrossTabStateKeepsChatInput() throws {
        let app = launchApp()
        XCTAssertTrue(messageInput(in: app).waitForExistence(timeout: Self.slowRunnerTimeout), "Chat input should exist on launch")

        selectTab("Assistant", in: app)
        XCTAssertTrue(app.staticTexts["Explore AI Capabilities"].waitForExistence(timeout: Self.slowRunnerTimeout))
        selectTab("Model", in: app)
        XCTAssertTrue(app.navigationBars["Model"].waitForExistence(timeout: Self.slowRunnerTimeout))
        selectTab("Settings", in: app)
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: Self.slowRunnerTimeout))
        selectTab("Chat", in: app)

        XCTAssertTrue(
            messageInput(in: app).waitForExistence(timeout: Self.slowRunnerTimeout),
            "Chat input should still be present after visiting other tabs"
        )
        XCTAssertTrue(
            app.staticTexts["Ask anything — all responses run on-device."].waitForExistence(timeout: Self.slowRunnerTimeout),
            "Chat empty state should still be present after visiting other tabs"
        )
    }
}
