//
//  GenerationUITests.swift
//  PrysmUITests
//
//  Asking and being answered, end to end. Only the model is scripted: the app
//  launches with "-uiTestModel" because CI has no on-device model.
//

import XCTest

final class GenerationUITests: XCTestCase {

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

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: - Helpers

    /// Launches with a model script (see ScriptedModelService.Script). A seeded launch
    /// also removes chats an interrupted earlier run left in the test store.
    @MainActor
    private func launchApp(model script: String, store: String = "disk", seeded: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-hasSeenWelcome", "YES", "-uiTestConversationStore", store, "-uiTestModel", script
        ]
        if seeded {
            app.launchArguments += ["-uiTestSeedConversation", "YES", "-uiTestEmptyConversationStore", "YES"]
        }
        app.launch()
        XCTAssertTrue(
            messageInput(in: app).waitForExistence(timeout: Self.slowRunnerTimeout),
            "Chat input should exist, with no unavailable-model sheet over it"
        )
        return app
    }

    @MainActor
    private func messageInput(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == 'Message input'"))
            .firstMatch
    }

    @MainActor
    private func bubble(_ text: String, in app: XCUIApplication) -> XCUIElement {
        bubbles(text, in: app).firstMatch
    }

    @MainActor
    private func bubbles(_ text: String, in app: XCUIApplication) -> XCUIElementQuery {
        app.staticTexts.matching(NSPredicate(format: "label == %@", text))
    }

    @MainActor
    private func type(_ text: String, in app: XCUIApplication) {
        let input = messageInput(in: app)
        input.tap()
        input.typeText(text)
        XCTAssertTrue(wait(for: input, toMatch: "value == %@", text), "The input should hold the typed text")
    }

    @MainActor
    private func send(_ text: String, in app: XCUIApplication) {
        type(text, in: app)
        app.buttons["Send message"].tap()
    }

    /// Must match ScriptedModelService.chunks(answering:earlierMessages:).
    private func answer(to prompt: String, earlierMessages: Int) -> String {
        "You asked: “\(prompt)”. Earlier messages: \(earlierMessages)."
    }

    @MainActor
    private func wait(for element: XCUIElement, toMatch format: String, _ arguments: CVarArg...) -> Bool {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: format, argumentArray: arguments),
            object: element
        )
        return XCTWaiter.wait(for: [expectation], timeout: Self.slowRunnerTimeout) == .completed
    }

    @MainActor
    private func assertReadyToSend(in app: XCUIApplication) {
        XCTAssertTrue(
            app.buttons["Send message"].waitForExistence(timeout: Self.slowRunnerTimeout),
            "Send should return once nothing is being answered"
        )
        XCTAssertFalse(app.buttons["Stop generating"].exists, "Stop should leave with the answer")
        XCTAssertFalse(app.staticTexts["Thinking..."].exists, "No loading state should remain")
    }

    // MARK: - Answers

    @MainActor
    func testAnswerGrowsIsShownOnceAndSurvivesRelaunch() throws {
        let app = launchApp(model: "reply")
        let lastSeeded = try XCTUnwrap(Self.seededMessages.last)
        XCTAssertTrue(bubble(lastSeeded, in: app).waitForExistence(timeout: Self.slowRunnerTimeout))
        // How many elements SwiftUI exposes for one bubble
        let elementsPerBubble = bubbles(lastSeeded, in: app).count

        send("First question", in: app)

        let firstAnswer = answer(to: "First question", earlierMessages: Self.seededMessages.count)
        let growing = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'You asked:'")).firstMatch
        var stages: [String] = []
        let deadline = Date(timeIntervalSinceNow: Self.answerTimeout)
        while stages.last != firstAnswer && Date() < deadline {
            // A snapshot throws when the bubble is missing or being replaced, instead of failing the test
            if let text = (try? growing.snapshot())?.label, text != stages.last {
                stages.append(text)
            }
        }
        XCTAssertEqual(stages.last, firstAnswer, "The whole answer should arrive")
        XCTAssertGreaterThan(stages.count, 1, "The answer should be shown while it arrives")
        for (earlier, later) in zip(stages, stages.dropFirst()) {
            XCTAssertTrue(later.hasPrefix(earlier), "Text should only be added: \(stages)")
        }
        assertReadyToSend(in: app)
        XCTAssertEqual(bubbles(firstAnswer, in: app).count, elementsPerBubble, "The answer should be shown once")

        send("Second question", in: app)
        let secondAnswer = answer(to: "Second question", earlierMessages: Self.seededMessages.count + 2)
        XCTAssertTrue(
            bubble(secondAnswer, in: app).waitForExistence(timeout: Self.answerTimeout),
            "The first exchange should be context for the second"
        )
        assertReadyToSend(in: app)

        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: Self.slowRunnerTimeout), "App should quit before relaunching")
        let relaunched = launchApp(model: "reply", seeded: false)
        for text in ["Second question", secondAnswer] {
            XCTAssertTrue(
                bubble(text, in: relaunched).waitForExistence(timeout: Self.slowRunnerTimeout),
                "Should survive a relaunch: \(text)"
            )
            XCTAssertEqual(bubbles(text, in: relaunched).count, elementsPerBubble, "Should be restored once: \(text)")
        }
    }

    @MainActor
    func testRegenerateReplacesTheLastAnswer() throws {
        let app = launchApp(model: "reply", store: "memory")
        let lastSeeded = try XCTUnwrap(Self.seededMessages.last)
        XCTAssertTrue(bubble(lastSeeded, in: app).waitForExistence(timeout: Self.slowRunnerTimeout))
        let elementsPerBubble = bubbles(lastSeeded, in: app).count

        send("First question", in: app)
        // Counts the earlier messages, so it only stays the same if the old answer is not one of them
        let expectedAnswer = answer(to: "First question", earlierMessages: Self.seededMessages.count)
        XCTAssertTrue(bubble(expectedAnswer, in: app).waitForExistence(timeout: Self.answerTimeout))
        assertReadyToSend(in: app)

        let regenerate = app.buttons.matching(identifier: "Regenerate answer")
        XCTAssertTrue(
            regenerate.firstMatch.waitForExistence(timeout: Self.slowRunnerTimeout),
            "The last answer should offer Regenerate"
        )
        XCTAssertEqual(regenerate.count, 1, "Only the last answer should offer Regenerate")
        regenerate.firstMatch.tap()
        XCTAssertTrue(
            app.buttons["Stop generating"].waitForExistence(timeout: Self.slowRunnerTimeout),
            "Regenerating should be stoppable, like any answer"
        )
        XCTAssertEqual(regenerate.count, 0, "Regenerate should not be offered during an answer")

        XCTAssertTrue(
            bubble(expectedAnswer, in: app).waitForExistence(timeout: Self.answerTimeout),
            "A new answer should arrive"
        )
        assertReadyToSend(in: app)
        XCTAssertEqual(bubbles("First question", in: app).count, elementsPerBubble, "The message should be shown once")
        XCTAssertEqual(bubbles(expectedAnswer, in: app).count, elementsPerBubble, "The answer should be shown once")
    }

    // MARK: - Stop

    @MainActor
    func testStopKeepsPartialAnswerAcrossRelaunch() throws {
        let app = launchApp(model: "hold")
        send("First question", in: app)

        let partial = "You asked: “First question”. Earlier messages:"
        XCTAssertTrue(bubble(partial, in: app).waitForExistence(timeout: Self.answerTimeout), "Text should arrive")
        XCTAssertFalse(app.buttons["Send message"].exists, "Stop should replace Send during an answer")
        app.buttons["Stop generating"].tap()

        assertReadyToSend(in: app)
        XCTAssertTrue(bubble(partial, in: app).exists, "The text that arrived should stay")
        XCTAssertFalse(app.alerts.firstMatch.exists, "Stopping is not an error")

        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: Self.slowRunnerTimeout), "App should quit before relaunching")
        let relaunched = launchApp(model: "hold", seeded: false)
        XCTAssertTrue(
            bubble(partial, in: relaunched).waitForExistence(timeout: Self.slowRunnerTimeout),
            "A stopped answer should be saved"
        )
    }

    @MainActor
    func testStopBeforeAnyTextReturnsMessageUnlessSomethingWasTyped() throws {
        let app = launchApp(model: "silent", store: "memory")
        let input = messageInput(in: app)

        send("First question", in: app)
        let stop = app.buttons["Stop generating"]
        XCTAssertTrue(stop.waitForExistence(timeout: Self.slowRunnerTimeout), "Stop should be offered before any text")
        stop.tap()
        assertReadyToSend(in: app)
        XCTAssertTrue(wait(for: input, toMatch: "value == 'First question'"), "The message should come back")
        XCTAssertFalse(bubble("First question", in: app).exists, "An unanswered message should leave no bubble")

        app.buttons["Send message"].tap()
        XCTAssertTrue(stop.waitForExistence(timeout: Self.slowRunnerTimeout), "Sending again should work")
        type("Something else", in: app)
        stop.tap()
        assertReadyToSend(in: app)
        XCTAssertTrue(wait(for: input, toMatch: "value == 'Something else'"), "Typed text should not be replaced")
    }

    // MARK: - Recovery

    @MainActor
    func testFailedMessageComesBackAndRetrySucceeds() throws {
        let app = launchApp(model: "fail-once", store: "memory")
        let lastSeeded = try XCTUnwrap(Self.seededMessages.last)
        XCTAssertTrue(bubble(lastSeeded, in: app).waitForExistence(timeout: Self.slowRunnerTimeout))
        let elementsPerBubble = bubbles(lastSeeded, in: app).count

        send("First question", in: app)
        let alert = app.alerts["Error"]
        XCTAssertTrue(alert.waitForExistence(timeout: Self.answerTimeout), "A failure should be explained")
        alert.buttons["OK"].tap()
        XCTAssertTrue(wait(for: alert, toMatch: "exists == false"), "OK should dismiss the alert")
        XCTAssertTrue(
            wait(for: messageInput(in: app), toMatch: "value == 'First question'"),
            "The message should come back for a retry"
        )

        app.buttons["Send message"].tap()
        XCTAssertTrue(
            bubble(answer(to: "First question", earlierMessages: Self.seededMessages.count), in: app)
                .waitForExistence(timeout: Self.answerTimeout),
            "The retry should be answered"
        )
        assertReadyToSend(in: app)
        XCTAssertEqual(
            bubbles("First question", in: app).count, elementsPerBubble,
            "The failed attempt should not leave a second bubble"
        )
    }

    @MainActor
    func testOverflowIsAnsweredAndKeepsEarlierMessages() throws {
        let app = launchApp(model: "overflow-once", store: "memory")

        send("First question", in: app)

        // The retry starts a new session that knows the earlier messages only by summary
        XCTAssertTrue(
            bubble(answer(to: "First question", earlierMessages: 0), in: app)
                .waitForExistence(timeout: Self.answerTimeout),
            "The answer should arrive in spite of the overflow"
        )
        assertReadyToSend(in: app)
        XCTAssertFalse(app.alerts.firstMatch.exists, "A recovered overflow is not an error")
        for text in Self.seededMessages.reversed() {
            // The list only builds rows near the visible part
            for _ in 0..<5 where !bubble(text, in: app).exists {
                app.swipeDown()
            }
            XCTAssertTrue(bubble(text, in: app).exists, "Earlier message should still be shown: \(text)")
        }
    }

    // MARK: - Examples

    @MainActor
    func testRecipeExampleShowsItsResult() throws {
        let app = launchApp(model: "reply", store: "memory")
        app.tabBars.buttons["Assistant"].tap()
        let examples = app.navigationBars.buttons["Examples"]
        XCTAssertTrue(examples.waitForExistence(timeout: Self.slowRunnerTimeout), "Examples segment should exist")
        examples.tap()
        let recipes = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Recipe Ideas'")).firstMatch
        XCTAssertTrue(recipes.waitForExistence(timeout: Self.slowRunnerTimeout), "Recipe example should be listed")
        recipes.tap()
        XCTAssertTrue(
            app.navigationBars["Recipe Ideas"].waitForExistence(timeout: Self.slowRunnerTimeout),
            "Example should open in a sheet"
        )

        let prompt = app.textViews.firstMatch.exists ? app.textViews.firstMatch : app.textFields.firstMatch
        prompt.tap()
        prompt.typeText("Pasta")
        let generate = app.buttons["Generate"]
        XCTAssertTrue(wait(for: generate, toMatch: "isEnabled == true"), "Generate should enable with a prompt")
        generate.tap()

        let result = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Scripted Pasta'")).firstMatch
        if !result.waitForExistence(timeout: Self.slowRunnerTimeout) {
            app.swipeUp()
        }
        XCTAssertTrue(result.waitForExistence(timeout: Self.slowRunnerTimeout), "The recipe should be shown")
    }
}
