//
//  AccessibilityUITests.swift
//  PrysmUITests
//
//  Apple's accessibility audit on the main screens, in light and dark
//  appearance and with the largest text. Keeps a screenshot of each.
//  Left out on macOS, which has no tab bar or touch.
//

#if os(iOS)
import XCTest

final class AccessibilityUITests: XCTestCase {

    /// Loaded macOS runners keep the app busy for several seconds after a tap.
    private static let slowRunnerTimeout: TimeInterval = 10

    private static let emptyStateSubtitle = "Ask anything — all responses run on-device."

    /// Findings of every screen, so that one run reports them all.
    private var findings: [String] = []

    override func setUpWithError() throws {
        continueAfterFailure = false
        findings = []
    }

    // MARK: - Helpers

    @MainActor
    private func launchApp(_ arguments: [String], model script: String = "reply") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-hasSeenWelcome", "YES", "-uiTestConversationStore", "memory",
            "-uiTestSeedConversation", "YES", "-uiTestModel", script,
            // Settings a person may have changed on this simulator
            "-fontSize", "system", "-accentColor", "blue", "-useCustomInstructions", "NO"
        ] + arguments
        app.launch()
        XCTAssertTrue(app.buttons["Chats"].waitForExistence(timeout: Self.slowRunnerTimeout), "Chat should open")
        return app
    }

    @MainActor
    private func audit(_ screen: String, in app: XCUIApplication) throws {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "\(name) \(screen)"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        try app.performAccessibilityAudit { issue in
            // Recorded instead of failing here, so that the other screens are audited too
            self.findings.append("\(screen): \(issue.compactDescription) – \(issue.element?.debugDescription.prefix(160) ?? "no element")")
            return true
        }
    }

    @MainActor
    private func auditMainScreens(_ arguments: [String]) throws {
        let app = launchApp(arguments)
        try audit("Chat", in: app)

        app.buttons["Chats"].tap()
        XCTAssertTrue(app.navigationBars["Chats"].waitForExistence(timeout: Self.slowRunnerTimeout))
        try audit("Chats", in: app)
        app.navigationBars["Chats"].buttons["Close"].tap()

        let newChat = app.buttons["New Chat"]
        XCTAssertTrue(newChat.waitForExistence(timeout: Self.slowRunnerTimeout))
        newChat.tap()
        XCTAssertTrue(app.staticTexts[Self.emptyStateSubtitle].waitForExistence(timeout: Self.slowRunnerTimeout))
        try audit("Empty chat", in: app)

        app.tabBars.buttons["Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: Self.slowRunnerTimeout))
        try audit("Settings", in: app)

        app.tabBars.buttons["Model"].tap()
        let parameters = app.buttons["Parameters"]
        XCTAssertTrue(parameters.waitForExistence(timeout: Self.slowRunnerTimeout))
        parameters.tap()
        XCTAssertTrue(app.sliders.firstMatch.waitForExistence(timeout: Self.slowRunnerTimeout))
        try audit("Parameters", in: app)

        XCTAssertTrue(findings.isEmpty, "\(findings.count) findings:\n" + findings.joined(separator: "\n"))
    }

    // MARK: - Audits

    @MainActor
    func testAuditInLightAppearance() throws {
        try auditMainScreens(["-appearanceMode", "light"])
    }

    @MainActor
    func testAuditInDarkAppearance() throws {
        try auditMainScreens(["-appearanceMode", "dark"])
    }

    @MainActor
    func testAuditWithLargestText() throws {
        try auditMainScreens([
            "-appearanceMode", "light",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ])
    }

    // MARK: - Reading position

    @MainActor
    func testScrollingUpDuringAnswerKeepsThePlace() throws {
        // At this size the seeded chat is several screens long
        let app = launchApp(
            ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"],
            model: "endless"
        )
        let first = app.otherElements.matching(NSPredicate(format: "label == 'You said'")).firstMatch
        let input = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == 'Message input'")).firstMatch
        XCTAssertTrue(input.waitForExistence(timeout: Self.slowRunnerTimeout))
        input.tap()
        input.typeText("Next")
        app.buttons["Send message"].tap()
        XCTAssertTrue(app.buttons["Stop generating"].waitForExistence(timeout: Self.slowRunnerTimeout))

        // Drags above the keyboard, which covers the middle of the chat
        let top = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.18))
        let bottom = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.42))
        for _ in 0..<20 where !(first.exists && first.isHittable) {
            top.press(forDuration: 0.05, thenDragTo: bottom)
        }
        XCTAssertTrue(first.isHittable, "The start of the chat should be reachable during an answer")

        // Long enough for several more paragraphs
        let moreText = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isHittable == false"), object: first)
        XCTAssertEqual(
            XCTWaiter.wait(for: [moreText], timeout: 6), .timedOut,
            "An arriving answer should not move the person away"
        )
        let stop = app.buttons["Stop generating"]
        XCTAssertTrue(stop.exists, "The answer should still be arriving")
        stop.tap()
    }

    // MARK: - Speakers

    @MainActor
    func testMessagesNameTheirSpeakerAndKeepTheirText() throws {
        let app = launchApp([])

        for (speaker, text) in [
            ("You said", "Does it need an account?"),
            ("Prysm said", "No account, API key or server is required.")
        ] {
            let messages = app.otherElements.matching(NSPredicate(format: "label == %@", speaker))
            XCTAssertTrue(messages.firstMatch.waitForExistence(timeout: Self.slowRunnerTimeout), "\(speaker) should be exposed")
            XCTAssertEqual(messages.count, 2, "Each message should name its speaker once")
            XCTAssertTrue(
                messages.containing(NSPredicate(format: "label == %@", text)).firstMatch.exists,
                "The text should stay readable inside its message"
            )
        }
    }
}
#endif
