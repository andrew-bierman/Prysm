//
//  AccessibilityAudit.swift
//  PrysmUITests
//
//  Apple's accessibility audit and the measurements that go with it, shared by
//  the accessibility tests. Left out on macOS, which has no tab bar or touch.
//

#if os(iOS)
import XCTest

private struct AuditIssue {
    let text: String
    var label = ""
    var hasElement = true
    /// Or under the `bottomBar` of the audit.
    var isUnderTabBar = false
    var isUnderNavigationBar = false
    /// Where to measure the contrast, for text.
    var textFrame: CGRect?
}

extension XCTestCase {

    @MainActor
    func launchForAudit(
        _ arguments: [String],
        hasSeenWelcome: Bool = true,
        modelUnavailable: Bool = false
    ) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-hasSeenWelcome", hasSeenWelcome ? "YES" : "NO",
            "-uiTestConversationStore", "memory",
            // Settings a person may have changed on this simulator
            "-fontSize", "system", "-accentColor", "blue", "-useCustomInstructions", "NO"
        ] + arguments
        if modelUnavailable {
            // FoundationModels reads this. A scripted model would always be available.
            app.launchEnvironment["FOUNDATION_MODELS_AVAILABILITY_OVERRIDE"] = "appleIntelligenceNotEnabled"
        } else {
            app.launchArguments += ["-uiTestModel", "reply"]
        }
        app.launch()
        return app
    }

    /// Taps, and taps once more if nothing happened: loaded runners can swallow a tap.
    @MainActor
    func tap(_ element: XCUIElement, toShow target: XCUIElement) {
        let slowRunnerTimeout: TimeInterval = 10
        XCTAssertTrue(element.waitForExistence(timeout: slowRunnerTimeout), "\(element) should exist")
        element.tap()
        if target.waitForExistence(timeout: 3) { return }
        if element.exists && element.isHittable {
            XCTContext.runActivity(named: "The first tap on \(element) had no effect") { _ in }
            element.tap()
        }
        XCTAssertTrue(target.waitForExistence(timeout: slowRunnerTimeout), "\(element) should show \(target)")
    }

    // MARK: - Audit

    /// Audits what is on screen and returns the findings.
    ///
    /// Only pass `measuresTextSize` for a screen whose text `assertTextGrows` measures.
    /// `bottomBar` is a bar that is not a tab bar but that content scrolls under as well.
    /// `isExpected` gets the type of a text size finding and its label, or nil without an element.
    @MainActor
    func audit(
        _ screen: String,
        in app: XCUIApplication,
        measuresTextSize: Bool = false,
        bottomBar: CGRect? = nil,
        isExpected: @escaping (XCUIAccessibilityAuditType, String?) -> Bool = { _, _ in false }
    ) throws -> [String] {
        func issues(for types: XCUIAccessibilityAuditType, on screen: String) throws -> [AuditIssue] {
            try auditIssues(
                for: types, on: screen, in: app, measuresTextSize: measuresTextSize,
                bottomBar: bottomBar, isExpected: isExpected
            )
        }

        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "\(name) \(screen)"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        let everythingElse = XCUIAccessibilityAuditType.all.subtracting(.contrast)
        var findings = try issues(for: everythingElse, on: screen).map(\.text)

        var contrast = try issues(for: .contrast, on: screen)
        let covered = contrast.filter(\.isUnderTabBar)
        if !covered.isEmpty {
            // The tab bar shows through to these. Scrolled clear of it, they have to pass.
            scrollForward(in: app)
            // They count wherever they are now, as tall text can reach the navigation bar. Other
            // text that the scroll moved under the navigation bar was in the clear before it.
            let coveredLabels = Set(covered.map(\.label))
            contrast = contrast.filter { !$0.isUnderTabBar }
                + (try issues(for: .contrast, on: "\(screen), scrolled")).filter {
                    coveredLabels.contains($0.label) || !($0.isUnderNavigationBar || $0.isUnderTabBar)
                }
        }
        if contrast.contains(where: { !$0.hasElement }) {
            // Text that fades out under the tab bar is reported without an element.
            // Nothing is under it at the end of the screen, so there it has to pass.
            for _ in 0..<6 { app.swipeUp(velocity: .fast) }
            contrast = contrast.filter(\.hasElement)
                + (try issues(for: .contrast, on: "\(screen), at the end"))
        }
        findings += contrast.map(\.text)
        return findings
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
    func scrollForward(in app: XCUIApplication) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.7))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.35))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
    }

    @MainActor
    private func auditIssues(
        for types: XCUIAccessibilityAuditType,
        on screen: String,
        in app: XCUIApplication,
        measuresTextSize: Bool,
        bottomBar: CGRect?,
        isExpected: @escaping (XCUIAccessibilityAuditType, String?) -> Bool
    ) throws -> [AuditIssue] {
        let navigationBars = app.navigationBars.allElementsBoundByIndex.map(\.frame)
        let tabBars = app.tabBars.allElementsBoundByIndex.map(\.frame) + [bottomBar].compactMap { $0 }
        // Text that grows during the audit pushes the rows below it off these screens, and
        // the audit then reports those rows. With measuresTextSize, assertTextGrows measures them.
        let textSizeTypes: XCUIAccessibilityAuditType = [.dynamicType, .textClipped]
        let attempts = 4
        var unfinishedAudits = 0
        var isAfterUnfinishedAudit = false
        while unfinishedAudits < attempts {
            var issues: [AuditIssue] = []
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
                    } else if textSizeTypes.contains(issue.auditType), isExpected(issue.auditType, element?.label) {
                        XCTContext.runActivity(named: "Set aside, expected: \(text)") { _ in }
                    } else {
                        issues.append(AuditIssue(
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
                if isAfterUnfinishedAudit {
                    // An audit that does not finish can leave the text enlarged, which can cause
                    // findings and hide others. This one has put it back, so only the next counts.
                    isAfterUnfinishedAudit = false
                    let found = issues.map(\.text).joined(separator: "\n")
                    XCTContext.runActivity(named: "The audit of \(screen) is repeated: \(found)") { _ in }
                    continue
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
                unfinishedAudits += 1
                XCTContext.runActivity(named: "Audit \(unfinishedAudits) of \(screen) did not finish") { _ in }
                isAfterUnfinishedAudit = true
            }
        }
        return [AuditIssue(text: "\(screen): the audit did not finish in \(attempts) attempts")]
    }

    // MARK: - Text size

    /// Checks that every text is still there at the largest text size, and taller.
    @MainActor
    func assertTextGrows(
        on screen: String,
        from before: [String: CGFloat],
        to after: [String: CGFloat],
        except leftOut: Set<String> = []
    ) {
        let missing = Set(before.keys).subtracting(after.keys)
            .subtracting(leftOut)
            .filter { !$0.hasSuffix("KB") && !$0.hasSuffix("MB") && !$0.hasSuffix("bytes") }
        XCTAssertEqual(missing, [], "\(screen) should show the same text at the largest size")
        let fixed = before.filter { text, height in after[text].map { $0 < height * 1.5 } ?? false }
        XCTAssertEqual(fixed, [:], "Text on \(screen) should grow with the text size")
    }

    /// The height of every text in the list on screen, by its wording. Scrolls to its end.
    @MainActor
    func textHeightsToTheEnd(of app: XCUIApplication) throws -> [String: CGFloat] {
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
}
#endif
