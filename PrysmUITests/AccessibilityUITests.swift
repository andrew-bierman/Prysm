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

    private static let formScreens = ["Settings", "Parameters"]

    /// Texts far down on each of these screens.
    private static let lastTexts = [
        "Settings": ["Cache Size", "Clear Cache", "Terms of Service"],
        "Parameters": ["Behavior", "Context Window", "Reset to Defaults"]
    ]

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

        let everythingElse = XCUIAccessibilityAuditType.all.subtracting(.contrast)
        findings += try issues(for: everythingElse, on: screen, in: app).map(\.text)

        var contrast = try issues(for: .contrast, on: screen, in: app)
        let covered = contrast.filter(\.isUnderTabBar)
        if !covered.isEmpty {
            // The tab bar shows through to these. Scrolled clear of it, they have to pass.
            scrollForward(in: app)
            // What the scroll moved under the navigation bar was in the clear before it
            let clear = try issues(for: .contrast, on: "\(screen), scrolled", in: app)
                .filter { !$0.isUnderNavigationBar }
            let coveredLabels = Set(covered.map(\.label))
            contrast = contrast.filter { !$0.isUnderTabBar }
                + clear.filter { !$0.isUnderTabBar || coveredLabels.contains($0.label) }
        }
        if contrast.contains(where: { !$0.hasElement }) {
            // Text that fades out under the tab bar is reported without an element.
            // Nothing is under it at the end of the screen, so there it has to pass.
            for _ in 0..<6 { app.swipeUp(velocity: .fast) }
            contrast = contrast.filter(\.hasElement)
                + (try issues(for: .contrast, on: "\(screen), at the end", in: app))
        }
        findings += contrast.map(\.text)
    }

    private struct Issue {
        let text: String
        var label = ""
        var hasElement = true
        var isUnderTabBar = false
        var isUnderNavigationBar = false
        /// Where to measure the contrast, for text.
        var textFrame: CGRect?
    }

    /// Whether the text in the frame has a contrast of 4.5 to 1. The audit reports some text
    /// next to a navigation bar that has it, so what it reports is measured.
    @MainActor
    private func isReadable(_ frame: CGRect, in screenshot: XCUIScreenshot, of window: CGRect) -> Bool {
        guard let screen = screenshot.image.cgImage, window.width > 0 else { return false }
        let scale = CGFloat(screen.width) / window.width
        let area = frame.applying(CGAffineTransform(scaleX: scale, y: scale)).integral
        guard let text = screen.cropping(to: area) else { return false }

        var pixels = [UInt8](repeating: 0, count: text.width * text.height * 4)
        let isDrawn = pixels.withUnsafeMutableBytes { buffer in
            guard let space = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(
                data: buffer.baseAddress, width: text.width, height: text.height,
                bitsPerComponent: 8, bytesPerRow: text.width * 4, space: space,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            ) else { return false }
            context.draw(text, in: CGRect(x: 0, y: 0, width: text.width, height: text.height))
            return true
        }
        guard isDrawn else { return false }

        var counts: [[UInt8]: Int] = [:]
        for start in stride(from: 0, to: pixels.count, by: 4) {
            counts[Array(pixels[start..<start + 3]), default: 0] += 1
        }
        guard let background = counts.max(by: { $0.value < $1.value })?.key else { return false }
        func luminance(_ color: [UInt8]) -> Double {
            let linear = color.map { component -> Double in
                let value = Double(component) / 255
                return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
        }
        let backgroundLuminance = luminance(background)
        var ink = 0
        var readableInk = 0
        for (color, count) in counts {
            let pair = [luminance(color), backgroundLuminance].sorted()
            let contrast = (pair[1] + 0.05) / (pair[0] + 0.05)
            if contrast > 1.5 { ink += count }
            if contrast >= 4.5 { readableInk += count }
        }
        // The edges of letters are blended with the background, so not all of it can be
        return ink > 0 && readableInk * 2 >= ink
    }

    /// Moves the screen up by less than half its height. Drags along the margin,
    /// where there is no slider or button.
    @MainActor
    private func scrollForward(in app: XCUIApplication) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.7))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.35))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
    }

    @MainActor
    private func issues(
        for types: XCUIAccessibilityAuditType,
        on screen: String,
        in app: XCUIApplication
    ) throws -> [Issue] {
        let navigationBars = app.navigationBars.allElementsBoundByIndex.map(\.frame)
        let tabBars = app.tabBars.allElementsBoundByIndex.map(\.frame)
        // Text that grows during the audit pushes the rows below it off these screens, and
        // the audit then reports those rows. testTextGrowsWithTheTextSize measures them.
        let measuresTextSize = Self.formScreens.contains(screen)
        let textSizeTypes: XCUIAccessibilityAuditType = [.dynamicType, .textClipped]
        let attempts = 3
        for attempt in 1...attempts {
            var issues: [Issue] = []
            do {
                // Recorded instead of failing here, so that the other screens are audited too
                let screenshot = types == .contrast ? app.screenshot() : nil
                try app.performAccessibilityAudit(for: types) { issue in
                    let element = issue.element
                    let text = "\(screen): \(issue.compactDescription) – "
                        + (element.map { String($0.debugDescription.prefix(160)) } ?? "no element")
                    // iOS keeps the text of navigation bars small and cuts long titles, in every app
                    let isSystemText = textSizeTypes.contains(issue.auditType)
                        && navigationBars.contains { bar in element.map { bar.contains($0.frame) } ?? false }
                    if isSystemText {
                        XCTContext.runActivity(named: "Set aside, in the navigation bar: \(text)") { _ in }
                    } else if measuresTextSize, issue.auditType == .dynamicType {
                        XCTContext.runActivity(named: "Set aside, measured separately: \(text)") { _ in }
                    } else {
                        issues.append(Issue(
                            text: text,
                            label: element?.label ?? "",
                            hasElement: element != nil,
                            isUnderTabBar: tabBars.contains { bar in element.map { bar.intersects($0.frame) } ?? false },
                            isUnderNavigationBar: navigationBars.contains { bar in
                                element.map { $0.frame.minY < bar.maxY && !bar.contains($0.frame) } ?? false
                            },
                            textFrame: element.flatMap { $0.elementType == .staticText ? $0.frame : nil }
                        ))
                    }
                    return true
                }
                guard let screenshot else { return issues }
                let window = app.frame
                return issues.filter { issue in
                    guard let frame = issue.textFrame, !issue.isUnderTabBar,
                          isReadable(frame, in: screenshot, of: window) else { return true }
                    XCTContext.runActivity(named: "Set aside, measured as readable: \(issue.text)") { _ in }
                    return false
                }
            } catch let error as NSError where error.code == -56 {
                // The audit did not finish in time, as happens on a loaded runner
                XCTContext.runActivity(named: "Audit \(attempt) of \(screen) did not finish") { _ in }
            }
        }
        return [Issue(text: "\(screen): the audit did not finish in \(attempts) attempts")]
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

    // MARK: - Text size

    @MainActor
    func testTextGrowsWithTheTextSize() throws {
        let normal = try textHeights(at: "UICTContentSizeCategoryL")
        let largest = try textHeights(at: "UICTContentSizeCategoryAccessibilityXXXL")

        for screen in Self.formScreens {
            let before = try XCTUnwrap(normal[screen])
            let after = try XCTUnwrap(largest[screen])
            // The words at the ends of the sliders are left out at accessibility sizes
            let missing = Set(before.keys).subtracting(after.keys)
                .subtracting(["Conservative", "Creative", "Short", "Long"])
                .filter { !$0.hasSuffix("KB") && !$0.hasSuffix("MB") && !$0.hasSuffix("bytes") }
            XCTAssertEqual(missing, [], "\(screen) should show the same text at the largest size")
            for text in Self.lastTexts[screen] ?? [] {
                XCTAssertNotNil(after[text], "\(screen) should have been read down to \(text)")
            }
            let fixed = before.filter { text, height in after[text].map { $0 < height * 1.5 } ?? false }
            XCTAssertEqual(fixed, [:], "Text on \(screen) should grow with the text size")
        }
    }

    /// The height of every text on the settings screens, by its wording.
    @MainActor
    private func textHeights(at size: String) throws -> [String: [String: CGFloat]] {
        let app = launchApp(["-UIPreferredContentSizeCategoryName", size])
        app.tabBars.buttons["Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: Self.slowRunnerTimeout))
        let settings = try textHeightsToTheEnd(of: app)

        app.tabBars.buttons["Model"].tap()
        let parameters = app.buttons["Parameters"]
        XCTAssertTrue(parameters.waitForExistence(timeout: Self.slowRunnerTimeout))
        parameters.tap()
        XCTAssertTrue(app.sliders.firstMatch.waitForExistence(timeout: Self.slowRunnerTimeout))
        return ["Settings": settings, "Parameters": try textHeightsToTheEnd(of: app)]
    }

    @MainActor
    private func textHeightsToTheEnd(of app: XCUIApplication) throws -> [String: CGFloat] {
        var heights: [String: CGFloat] = [:]
        var previous: [String: CGRect] = [:]
        for _ in 0..<25 {
            var frames: [String: CGRect] = [:]
            collectTexts(in: try app.collectionViews.firstMatch.snapshot(), into: &frames)
            if frames == previous { return heights }
            heights.merge(frames.mapValues(\.height)) { max($0, $1) }
            previous = frames
            scrollForward(in: app)
        }
        XCTFail("The end of the screen was not reached")
        return heights
    }

    @MainActor
    private func collectTexts(in element: any XCUIElementSnapshot, into frames: inout [String: CGRect]) {
        // The words of some rows are only in their button. Small buttons, such as a stepper's, keep their size.
        let isRowButton = [.button, .link].contains(element.elementType) && element.frame.width > 200
        if element.elementType == .staticText || isRowButton, !element.label.isEmpty {
            frames[element.label] = element.frame
        }
        for child in element.children {
            collectTexts(in: child, into: &frames)
        }
    }

    // MARK: - Reading position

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
        top.press(forDuration: 0.05, thenDragTo: bottom)

        // While the chat follows the answer, every paragraph moves the start of the answer up
        let answers = app.otherElements.matching(NSPredicate(format: "label == 'Prysm said'"))
        let answer = answers.element(boundBy: answers.count - 1)
        let place = answer.frame.minY
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 2))
        XCTAssertEqual(answer.frame.minY, place, accuracy: 2, "Scrolling up once should be enough to stop following")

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

    @MainActor
    func testReturningToTheEndFollowsTheAnswerAgain() throws {
        // At the usual text size, so that scrolling is faster than the arriving text
        let app = launchAppWithEndlessAnswer([])
        let answer = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'And another paragraph'")).firstMatch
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
        let app = launchApp(arguments, model: "endless")
        let input = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == 'Message input'")).firstMatch
        XCTAssertTrue(input.waitForExistence(timeout: Self.slowRunnerTimeout))
        input.tap()
        input.typeText("Next")
        app.buttons["Send message"].tap()
        XCTAssertTrue(app.buttons["Stop generating"].waitForExistence(timeout: Self.slowRunnerTimeout))
        let arriving = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'And another paragraph'")).firstMatch
        XCTAssertTrue(arriving.waitForExistence(timeout: Self.slowRunnerTimeout), "The answer should be arriving")
        return app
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
