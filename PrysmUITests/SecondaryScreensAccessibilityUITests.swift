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

    /// The end of the last text on each screen with a list. A row's words can be one label together.
    private static let lastTexts = [
        "Examples": "Try these examples to see what Prysm AI can do",
        "Instructions": "Warm and conversational",
        "Models": "Prysm uses Apple's privacy-focused on-device language model"
    ]

    /// Must match the pages of WelcomeView. Subtitles and descriptions by their first words.
    private static let welcomePages = [
        (title: "Welcome to Prysm AI", subtitle: "Your AI companion", description: "Experience the power"),
        (title: "Smart Conversations", subtitle: "Chat naturally", description: "Have meaningful conversations"),
        (title: "Creative Tools", subtitle: "Generate content", description: "Create recipes, stories"),
        (title: "Privacy First", subtitle: "Your data stays", description: "All processing happens locally")
    ]

    private static let unavailableReason = "Apple Intelligence is turned off"

    /// The texts and buttons of the sheet for an unavailable model, by their first words.
    private static let unavailableTexts = [
        "Apple Intelligence Not Available", unavailableReason, "Open Settings", "Continue Anyway"
    ]

    /// At accessibility sizes SwiftUI wraps the text of a Label around its icon, and the audit
    /// enlarges the text. It then reports these as clipped, although all of their text is shown.
    private static let wrappedLabels: [String: Set<String>] = [
        "Example": ["Generate"],
        "Models": [
            "On-Device Model", "Apple's privacy-focused language model",
            "Fast responses · Privacy-focused · Offline capable"
        ]
    ]

    /// Findings of every screen, so that one run reports them all.
    private var findings: [String] = []

    private var usesLargestText = false

    override func setUpWithError() throws {
        continueAfterFailure = false
        findings = []
    }

    private func assertNoFindings() {
        XCTAssertTrue(findings.isEmpty, "\(findings.count) findings:\n" + findings.joined(separator: "\n"))
    }

    @MainActor
    private func launch(
        _ arguments: [String],
        hasSeenWelcome: Bool = true,
        modelUnavailable: Bool = false
    ) -> XCUIApplication {
        usesLargestText = arguments.contains(Self.largestText[1])
        return launchForAudit(arguments, hasSeenWelcome: hasSeenWelcome, modelUnavailable: modelUnavailable)
    }

    /// A text that is set aside here has to be measured by one of the text growth tests.
    @MainActor
    private func record(_ screen: String, in app: XCUIApplication, bottomBar: CGRect? = nil) throws {
        let usesLargestText = usesLargestText
        let wrappedLabels = Self.wrappedLabels[screen] ?? []
        findings += try audit(
            screen, in: app, measuresTextSize: Self.lastTexts[screen] != nil, bottomBar: bottomBar,
            isExpected: { type, label in
                // Unless it is the largest already, the audit enlarges the text, and then reports
                // what that pushes off the screen without an element.
                guard let label else { return !usesLargestText }
                if type == .textClipped {
                    // The reason is audited with the largest text, where all of it is on screen
                    return wrappedLabels.contains(label)
                        || (!usesLargestText && label.hasPrefix(Self.unavailableReason))
                }
                return Self.unavailableTexts.contains { label.hasPrefix($0) }
            }
        )
    }

    /// The heights of the texts and buttons whose labels begin with these words.
    @MainActor
    private func heights(of labels: [String], in app: XCUIApplication) -> [String: CGFloat] {
        var heights: [String: CGFloat] = [:]
        for label in labels {
            let predicate = NSPredicate(format: "label BEGINSWITH %@", label)
            let texts = app.staticTexts.matching(predicate)
            // The chat behind a sheet can have the same text
            let text = texts.count > 1
                ? texts.allElementsBoundByIndex.first(where: \.isHittable) ?? texts.firstMatch
                : texts.firstMatch
            let element = text.exists ? text : app.buttons.matching(predicate).firstMatch
            XCTAssertTrue(element.waitForExistence(timeout: Self.slowRunnerTimeout), "\(label) should be shown")
            heights[label] = element.frame.height
        }
        return heights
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

    /// Returns the navigation bar of the example's sheet.
    @MainActor
    private func openExample(in app: XCUIApplication) -> XCUIElement {
        let example = app.navigationBars["Recipe Ideas"]
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Recipe Ideas'")).firstMatch, toShow: example)
        XCTAssertTrue(app.buttons["Generate"].waitForExistence(timeout: Self.slowRunnerTimeout))
        return example
    }

    @MainActor
    private func auditAssistantAndModels(_ arguments: [String]) throws {
        let app = launch(arguments)

        // The example first: auditing the list can scroll it away
        openExamples(in: app)
        let example = openExample(in: app)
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

        // Growing is not enough for the texts whose clipping is set aside: cut short they would
        // grow too. In full they are 7.6 or more times as high, and with a line less under 7.
        for text in Self.wrappedLabels["Models"] ?? [] {
            let before = try XCTUnwrap(normal["Models"]?[text], text)
            let after = try XCTUnwrap(largest["Models"]?[text], text)
            XCTAssertGreaterThan(after, before * 7, "\(text) should be shown in full")
        }
    }

    @MainActor
    private func textHeights(_ arguments: [String]) throws -> [String: [String: CGFloat]] {
        let app = launch(arguments)
        var heights: [String: [String: CGFloat]] = [:]
        openExamples(in: app)
        heights["Examples"] = try textHeightsToTheEnd(of: app)
        openInstructions(in: app)
        heights["Instructions"] = try textHeightsToTheEnd(of: app)
        openModels(in: app)
        heights["Models"] = try textHeightsToTheEnd(of: app)
        return heights
    }

    // MARK: - Text size in the sheets

    @MainActor
    func testSheetsTextGrowsWithTheTextSize() throws {
        let normal = sheetTextHeights(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"])
        let largest = sheetTextHeights(Self.largestText)
        for (screen, before) in normal {
            assertTextGrows(on: screen, from: before, to: try XCTUnwrap(largest[screen]))
        }
    }

    @MainActor
    private func sheetTextHeights(_ arguments: [String]) -> [String: [String: CGFloat]] {
        var result: [String: [String: CGFloat]] = [:]

        var app = launch(arguments)
        openExamples(in: app)
        _ = openExample(in: app)
        result["Example"] = heights(of: ["What would you like?", "Generate"], in: app)

        app = launch(arguments, modelUnavailable: true)
        XCTAssertTrue(app.buttons["Continue Anyway"].waitForExistence(timeout: Self.slowRunnerTimeout))
        result["Unavailable model"] = heights(of: Self.unavailableTexts, in: app)

        app = launch(arguments, hasSeenWelcome: false)
        var current: String?
        for (title, subtitle, description) in Self.welcomePages {
            if let current {
                turnPage(from: current, to: title, in: app)
            } else {
                XCTAssertTrue(waitForPage(title, in: app, timeout: Self.slowRunnerTimeout), "Welcome should open")
            }
            current = title
            let button = title == Self.welcomePages.last?.title ? "Get Started" : "Continue"
            result[title] = heights(of: [title, subtitle, description, button], in: app)
        }
        return result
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
        let app = launch(arguments, hasSeenWelcome: false)
        var current: String?

        for (title, _, description) in Self.welcomePages {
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

            try record(title, in: app, bottomBar: bar)
            guard isTooLong else { continue }
            for _ in 0..<8 where lastText.frame.maxY > bar.minY {
                app.swipeUp()
            }
            XCTAssertLessThanOrEqual(lastText.frame.maxY, bar.minY, "\(title) should scroll clear of the bar")
            try record("\(title), end", in: app, bottomBar: bar)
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
        let app = launch(arguments, modelUnavailable: true)
        XCTAssertTrue(
            app.buttons["Continue Anyway"].waitForExistence(timeout: Self.slowRunnerTimeout),
            "An unavailable model should be explained"
        )
        try record("Unavailable model", in: app)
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
