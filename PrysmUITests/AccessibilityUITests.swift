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

    /// Audited with measuresTextSize, so testTextGrowsWithTheTextSize has to measure them.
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
    private func launchApp(_ arguments: [String]) -> XCUIApplication {
        let app = launchForAudit(["-uiTestSeedConversation", "YES"] + arguments)
        XCTAssertTrue(app.buttons["Chats"].waitForExistence(timeout: Self.slowRunnerTimeout), "Chat should open")
        return app
    }

    @MainActor
    private func record(_ screen: String, in app: XCUIApplication) throws {
        findings += try audit(screen, in: app, measuresTextSize: Self.formScreens.contains(screen))
    }

    @MainActor
    private func auditMainScreens(_ arguments: [String]) throws {
        let app = launchApp(arguments)
        try record("Chat", in: app)

        app.buttons["Chats"].tap()
        XCTAssertTrue(app.navigationBars["Chats"].waitForExistence(timeout: Self.slowRunnerTimeout))
        try record("Chats", in: app)
        app.navigationBars["Chats"].buttons["Close"].tap()

        let newChat = app.buttons["New Chat"]
        XCTAssertTrue(newChat.waitForExistence(timeout: Self.slowRunnerTimeout))
        newChat.tap()
        XCTAssertTrue(app.staticTexts[Self.emptyStateSubtitle].waitForExistence(timeout: Self.slowRunnerTimeout))
        try record("Empty chat", in: app)

        app.tabBars.buttons["Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: Self.slowRunnerTimeout))
        try record("Settings", in: app)

        app.tabBars.buttons["Model"].tap()
        let parameters = app.buttons["Parameters"]
        XCTAssertTrue(parameters.waitForExistence(timeout: Self.slowRunnerTimeout))
        parameters.tap()
        XCTAssertTrue(app.sliders.firstMatch.waitForExistence(timeout: Self.slowRunnerTimeout))
        try record("Parameters", in: app)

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
            for text in Self.lastTexts[screen] ?? [] {
                XCTAssertNotNil(after[text], "\(screen) should have been read down to \(text)")
            }
            // The words at the ends of the sliders are left out at accessibility sizes
            assertTextGrows(
                on: screen, from: before, to: after, except: ["Conservative", "Creative", "Short", "Long"]
            )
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
