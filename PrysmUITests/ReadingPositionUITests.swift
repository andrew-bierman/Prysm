//
//  ReadingPositionUITests.swift
//  PrysmUITests
//
//  Whether the chat follows an answer while it arrives, and stays where the
//  person scrolled to. The keyboard is open, as it is after sending a message.
//  Left out on macOS, which has no touch.
//

#if os(iOS)
import XCTest

final class ReadingPositionUITests: XCTestCase {

    /// Loaded macOS runners keep the app busy for several seconds after a tap.
    private static let slowRunnerTimeout: TimeInterval = 10

    private static var isAnswer: NSPredicate { NSPredicate(format: "label CONTAINS 'And another paragraph'") }

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testScrollingUpDuringAnswerKeepsThePlace() throws {
        // At this size the seeded chat is several screens long
        let app = launchAppWithEndlessAnswer(
            ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        )
        let first = app.otherElements.matching(NSPredicate(format: "label == 'You said'")).firstMatch

        // Drags above the keyboard, which covers the middle of the chat
        let top = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.18))
        let bottom = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.42))
        let answer = app.staticTexts.matching(Self.isAnswer).firstMatch
        XCTAssertTrue(isFollowed(answer), "The chat should follow the answer to a message")
        top.press(forDuration: 0.05, thenDragTo: bottom)
        XCTAssertFalse(isFollowed(answer), "Scrolling up once should be enough to stop following")

        for _ in 0..<20 where !(first.exists && first.isHittable) {
            top.press(forDuration: 0.05, thenDragTo: bottom)
        }
        XCTAssertTrue(first.isHittable, "The start of the chat should be reachable during an answer")

        // Long enough for several more paragraphs
        let startFrame = first.frame
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 6))
        XCTAssertTrue(first.exists, "An arriving answer should not move the person away")
        XCTAssertEqual(
            first.frame.minY, startFrame.minY, accuracy: 4,
            "An arriving answer should not move the person away"
        )
        let stop = app.buttons["Stop generating"]
        XCTAssertTrue(stop.exists, "The answer should still be arriving")
        stop.tap()
    }

    @MainActor
    func testReturningToTheEndFollowsTheAnswerAgain() throws {
        // At the usual text size, so that scrolling is faster than the arriving text
        let app = launchAppWithEndlessAnswer([])
        let answer = app.staticTexts.matching(Self.isAnswer).firstMatch
        XCTAssertTrue(isFollowed(answer), "The chat should follow the answer to a message")
        // Long enough to stay on the screen when it is scrolled
        let deadline = Date(timeIntervalSinceNow: 60)
        while answer.frame.height < 350, Date() < deadline {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 1))
        }
        XCTAssertGreaterThanOrEqual(answer.frame.height, 350, "The answer should go on arriving")

        // Drags above the keyboard, which covers the middle of the chat
        let top = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.18))
        let bottom = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.42))
        top.press(forDuration: 0.05, thenDragTo: bottom)
        XCTAssertFalse(isFollowed(answer), "Scrolling up once should be enough to stop following")

        for _ in 0..<3 {
            bottom.press(forDuration: 0.05, thenDragTo: top, withVelocity: .fast, thenHoldForDuration: 0)
        }
        XCTAssertTrue(isFollowed(answer), "Back at the end, the chat should follow the answer again")
        app.buttons["Stop generating"].tap()
    }

    /// Whether arriving text moves the start of the answer up.
    @MainActor
    private func isFollowed(_ answer: XCUIElement) -> Bool {
        // Until a scroll has come to rest, it moves the answer itself
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 2))
        let start = answer.frame
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 4))
        let end = answer.frame
        XCTAssertGreaterThan(end.height, start.height, "The answer should go on arriving")
        return end.minY < start.minY - 2
    }

    /// Opens the app, sends a message, and waits for an answer that goes on until it is stopped.
    @MainActor
    private func launchAppWithEndlessAnswer(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-hasSeenWelcome", "YES", "-uiTestConversationStore", "memory",
            "-uiTestSeedConversation", "YES", "-uiTestModel", "endless",
            // A setting a person may have changed on this simulator
            "-fontSize", "system"
        ] + arguments
        app.launch()
        let input = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == 'Message input'")).firstMatch
        XCTAssertTrue(input.waitForExistence(timeout: Self.slowRunnerTimeout))
        input.tap()
        input.typeText("Next")
        app.buttons["Send message"].tap()
        XCTAssertTrue(app.buttons["Stop generating"].waitForExistence(timeout: Self.slowRunnerTimeout))
        XCTAssertTrue(app.staticTexts.matching(Self.isAnswer).firstMatch.waitForExistence(timeout: Self.slowRunnerTimeout), "The answer should be arriving")
        return app
    }
}
#endif
