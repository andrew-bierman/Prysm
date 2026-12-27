//
//  SecondaryScreensAccessibilityUITests.swift
//  PrysmUITests
//
//  Apple's accessibility audit on the Assistant and Models screens, an example,
//  the welcome pages and the sheet for an unavailable model, in light and dark
//  appearance and with the largest text. AccessibilityUITests has the other screens.
//

#if os(iOS)
import XCTest

final class SecondaryScreensAccessibilityUITests: XCTestCase {

    /// Loaded macOS runners keep the app busy for several seconds after a tap.
    private static let slowRunnerTimeout: TimeInterval = 10

    private static let largestText = [
        "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
    ]

    /// The end of the last text on each screen audited with measuresTextSize. A row's words can
    /// be one label together.
    private static let lastTexts = [
        "Examples": "Try these examples to see what Prysm AI can do",
        "Instructions": "Warm and conversational",
        "Models": "Prysm uses Apple's privacy-focused on-device language model"
    ]

    /// Must match the pages of WelcomeView. Descriptions by their first words.
    private static let welcomePages = [
        (title: "Welcome to Prysm AI", description: "Experience the power"),
        (title: "Smart Conversations", description: "Have meaningful conversations"),
        (title: "Creative Tools", description: "Create recipes, stories"),
        (title: "Privacy First", description: "All processing happens locally")
    ]

    /// Findings of every screen, so that one run reports them all.
    private var findings: [String] = []

    override func setUpWithError() throws {
        continueAfterFailure = false
        findings = []
    }

    private func assertNoFindings() {
        XCTAssertTrue(findings.isEmpty, "\(findings.count) findings:\n" + findings.joined(separator: "\n"))
    }

    // MARK: - Assistant and Model

    /// Taps, and taps once more if nothing happened: loaded runners can swallow a tap.
    @MainActor
    private func tap(_ element: XCUIElement, toShow target: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: Self.slowRunnerTimeout), "\(element) should exist")
        element.tap()
        if target.waitForExistence(timeout: 3) { return }
        if element.exists && element.isHittable {
            XCTContext.runActivity(named: "The first tap on \(element) had no effect") { _ in }
            element.tap()
        }
        XCTAssertTrue(target.waitForExistence(timeout: Self.slowRunnerTimeout), "\(element) should show \(target)")
    }

    @MainActor
    private func openExamples(in app: XCUIApplication) {
        tap(app.tabBars.buttons["Assistant"], toShow: app.staticTexts["Explore AI Capabilities"])
    }

    @MainActor
    private func openInstructions(in app: XCUIApplication) {
        let toggle = app.switches.matching(
            NSPredicate(format: "label CONTAINS 'Enable Custom Instructions'")
        ).firstMatch
        tap(app.navigationBars.buttons["Instructions"], toShow: toggle)
    }

    @MainActor
    private func openModels(in app: XCUIApplication) {
        tap(app.tabBars.buttons["Model"], toShow: app.staticTexts["Your AI Model"])
    }

    @MainActor
    private func record(_ screen: String, in app: XCUIApplication) throws {
        findings += try audit(screen, in: app, measuresTextSize: Self.lastTexts[screen] != nil)
    }

    @MainActor
    private func auditAssistantAndModels(_ arguments: [String]) throws {
        let app = launchForAudit(arguments)

        // The example first: auditing the list can scroll it away
        openExamples(in: app)
        let example = app.navigationBars["Recipe Ideas"]
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Recipe Ideas'")).firstMatch, toShow: example)
        XCTAssertTrue(app.buttons["Generate"].waitForExistence(timeout: Self.slowRunnerTimeout))
        try record("Example", in: app)
        example.buttons["Close"].tap()
        XCTAssertTrue(example.waitForNonExistence(timeout: Self.slowRunnerTimeout), "Close should dismiss the example")

        try record("Examples", in: app)

        openInstructions(in: app)
        try record("Instructions", in: app)

        openModels(in: app)
        try record("Models", in: app)

        assertNoFindings()
    }

    @MainActor
    func testAuditAssistantAndModelsInLightAppearance() throws {
        try auditAssistantAndModels(["-appearanceMode", "light"])
    }

    @MainActor
    func testAuditAssistantAndModelsInDarkAppearance() throws {
        try auditAssistantAndModels(["-appearanceMode", "dark"])
    }

    @MainActor
    func testAuditAssistantAndModelsWithLargestText() throws {
        try auditAssistantAndModels(["-appearanceMode", "light"] + Self.largestText)
    }

    @MainActor
    func testAssistantAndModelsTextGrowsWithTheTextSize() throws {
        let normal = try textHeights(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"])
        let largest = try textHeights(Self.largestText)

        for (screen, lastText) in Self.lastTexts {
            let before = try XCTUnwrap(normal[screen])
            let after = try XCTUnwrap(largest[screen])
            for heights in [before, after] {
                XCTAssertTrue(
                    heights.keys.contains { $0.hasSuffix(lastText) },
                    "\(screen) should have been read down to \(lastText)"
                )
            }
            assertTextGrows(on: screen, from: before, to: after)
        }
    }

    @MainActor
    private func textHeights(_ arguments: [String]) throws -> [String: [String: CGFloat]] {
        let app = launchForAudit(arguments)
        var heights: [String: [String: CGFloat]] = [:]
        openExamples(in: app)
        heights["Examples"] = try textHeightsToTheEnd(of: app)
        openInstructions(in: app)
        heights["Instructions"] = try textHeightsToTheEnd(of: app)
        openModels(in: app)
        heights["Models"] = try textHeightsToTheEnd(of: app)
        return heights
    }

    // MARK: - Welcome

    /// Whether the page with the title has stopped in the middle. The pages beside it can exist too.
    @MainActor
    private func waitForPage(_ title: String, in app: XCUIApplication, timeout: TimeInterval) -> Bool {
        let middle = app.frame.midX
        let text = app.staticTexts[title].firstMatch
        let deadline = Date(timeIntervalSinceNow: timeout)
        repeat {
            // A snapshot throws when the text is missing, instead of failing the test
            if let frame = (try? text.snapshot())?.frame, abs(frame.midX - middle) < 1 { return true }
        } while Date() < deadline
        return false
    }

    @MainActor
    private func turnPage(from current: String, to next: String, in app: XCUIApplication) {
        let continueButton = app.buttons["Continue"]
        continueButton.tap()
        if waitForPage(next, in: app, timeout: 3) { return }
        // Only from the page it was on, or a late first tap would make this one skip a page
        if waitForPage(current, in: app, timeout: 0) {
            XCTContext.runActivity(named: "The first tap on Continue had no effect") { _ in }
            continueButton.tap()
        }
        XCTAssertTrue(waitForPage(next, in: app, timeout: Self.slowRunnerTimeout), "Continue should show \(next)")
    }

    @MainActor
    private func auditWelcome(_ arguments: [String]) throws {
        let app = launchForAudit(arguments, hasSeenWelcome: false)
        var current: String?

        for (title, description) in Self.welcomePages {
            if let current {
                turnPage(from: current, to: title, in: app)
            } else {
                XCTAssertTrue(waitForPage(title, in: app, timeout: Self.slowRunnerTimeout), "Welcome should open")
            }
            current = title

            let isLast = title == Self.welcomePages.last?.title
            let button = app.buttons[isLast ? "Get Started" : "Continue"]
            XCTAssertTrue(button.waitForExistence(timeout: Self.slowRunnerTimeout))
            // The bar has the default padding above its button
            let top = button.frame.minY - 16
            let bar = CGRect(x: 0, y: top, width: app.frame.width, height: app.frame.maxY - top)
            let lastText = app.staticTexts.matching(
                NSPredicate(format: "label BEGINSWITH %@", description)
            ).firstMatch
            XCTAssertTrue(lastText.waitForExistence(timeout: Self.slowRunnerTimeout))
            let isTooLong = lastText.frame.maxY > bar.minY

            findings += try audit(title, in: app, bottomBar: bar)
            guard isTooLong else { continue }
            for _ in 0..<8 where lastText.frame.maxY > bar.minY {
                app.swipeUp()
            }
            XCTAssertLessThanOrEqual(lastText.frame.maxY, bar.minY, "\(title) should scroll clear of the bar")
            findings += try audit("\(title), end", in: app, bottomBar: bar)
        }
        assertNoFindings()
    }

    @MainActor
    func testAuditWelcomeInLightAppearance() throws {
        try auditWelcome(["-appearanceMode", "light"])
    }

    @MainActor
    func testAuditWelcomeInDarkAppearance() throws {
        try auditWelcome(["-appearanceMode", "dark"])
    }

    @MainActor
    func testAuditWelcomeWithLargestText() throws {
        try auditWelcome(["-appearanceMode", "light"] + Self.largestText)
    }

    // MARK: - Unavailable model

    @MainActor
    private func auditUnavailableModel(_ arguments: [String]) throws {
        let app = launchForAudit(arguments, modelUnavailable: true)
        XCTAssertTrue(
            app.buttons["Continue Anyway"].waitForExistence(timeout: Self.slowRunnerTimeout),
            "An unavailable model should be explained"
        )
        findings += try audit("Unavailable model", in: app)
        assertNoFindings()
    }

    @MainActor
    func testAuditUnavailableModelInLightAppearance() throws {
        try auditUnavailableModel(["-appearanceMode", "light"])
    }

    @MainActor
    func testAuditUnavailableModelInDarkAppearance() throws {
        try auditUnavailableModel(["-appearanceMode", "dark"])
    }

    @MainActor
    func testAuditUnavailableModelWithLargestText() throws {
        try auditUnavailableModel(["-appearanceMode", "light"] + Self.largestText)
    }
}
#endif
