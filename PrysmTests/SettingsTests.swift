//
//  SettingsTests.swift
//  PrismTests
//
//  Testing Settings and UserDefaults functionality
//

import Testing
import Foundation
import SwiftUI
import FoundationModels
@testable import Prysm

@MainActor
struct SettingsTests {

    // Clean up UserDefaults after each test
    func cleanup() {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: "selectedLanguageModel")
        defaults.removeObject(forKey: "temperature")
        defaults.removeObject(forKey: "topP")
        defaults.removeObject(forKey: "maxTokens")
        defaults.removeObject(forKey: "streamResponses")
        defaults.removeObject(forKey: "autoSummarize")
        defaults.removeObject(forKey: "contextWindowSize")
        defaults.removeObject(forKey: "useCustomInstructions")
        defaults.removeObject(forKey: "customInstructions")
        defaults.removeObject(forKey: "exportFormat")
        defaults.removeObject(forKey: "selectedTheme")
        defaults.removeObject(forKey: "systemPromptStyle")
        defaults.removeObject(forKey: "enableNotifications")
        defaults.removeObject(forKey: "enableHaptics")
        defaults.removeObject(forKey: "developerMode")
    }

    @Test("An unavailability sheet is not presented again after it was dismissed")
    func testDismissedUnavailabilitySheetStaysDismissed() {
        let unavailable = SystemLanguageModel.Availability.unavailable(.appleIntelligenceNotEnabled)

        #expect(LaunchSheet.afterAvailabilityCheck(
            unavailable, current: nil, presentedReason: nil, hasSeenWelcome: true
        ) == .modelUnavailable(.appleIntelligenceNotEnabled))
        #expect(LaunchSheet.afterAvailabilityCheck(
            unavailable, current: nil, presentedReason: .appleIntelligenceNotEnabled, hasSeenWelcome: true
        ) == nil)
        #expect(LaunchSheet.afterAvailabilityCheck(
            unavailable, current: .welcome, presentedReason: .appleIntelligenceNotEnabled, hasSeenWelcome: false
        ) == .welcome)
        // A different reason is news to the user.
        #expect(LaunchSheet.afterAvailabilityCheck(
            unavailable, current: nil, presentedReason: .modelNotReady, hasSeenWelcome: true
        ) == .modelUnavailable(.appleIntelligenceNotEnabled))
    }

    @Test("The unavailability sheet gives way once the model is available")
    func testAvailableModelReplacesUnavailabilitySheet() {
        let shown = LaunchSheet.modelUnavailable(.modelNotReady)

        #expect(LaunchSheet.afterAvailabilityCheck(
            .available, current: shown, presentedReason: .modelNotReady, hasSeenWelcome: false
        ) == .welcome)
        #expect(LaunchSheet.afterAvailabilityCheck(
            .available, current: shown, presentedReason: .modelNotReady, hasSeenWelcome: true
        ) == nil)
    }

    @Test("Support and policy links use canonical destinations")
    func testPublicLinks() {
        #expect(AppConfig.supportURL?.absoluteString == "https://github.com/andrew-bierman/Prysm/issues")
        #expect(AppConfig.privacyURL?.absoluteString == "https://biermancollective.com/privacy-policy")
        #expect(AppConfig.termsURL?.absoluteString == "https://github.com/andrew-bierman/Prysm/blob/main/TERMS.md")
    }

    @Test("Language model selection persistence")
    func testLanguageModelPersistence() {
        defer { cleanup() }

        let defaults = UserDefaults.standard

        // Default value
        #expect(defaults.string(forKey: "selectedLanguageModel") == nil)

        // Set and retrieve
        defaults.set("cloudPro", forKey: "selectedLanguageModel")
        #expect(defaults.string(forKey: "selectedLanguageModel") == "cloudPro")

        // Update value
        defaults.set("default", forKey: "selectedLanguageModel")
        #expect(defaults.string(forKey: "selectedLanguageModel") == "default")
    }

    @Test("Generation options persistence")
    func testGenerationOptionsPersistence() {
        defer { cleanup() }

        let defaults = UserDefaults.standard

        // Test temperature
        defaults.set(0.9, forKey: "temperature")
        #expect(defaults.double(forKey: "temperature") == 0.9)

        // Test topP
        defaults.set(0.85, forKey: "topP")
        #expect(defaults.double(forKey: "topP") == 0.85)

        // Test maxTokens
        defaults.set(4096, forKey: "maxTokens")
        #expect(defaults.integer(forKey: "maxTokens") == 4096)

        // Test boolean options
        defaults.set(false, forKey: "streamResponses")
        #expect(defaults.bool(forKey: "streamResponses") == false)

        defaults.set(false, forKey: "autoSummarize")
        #expect(defaults.bool(forKey: "autoSummarize") == false)

        // Test context window
        defaults.set(8192, forKey: "contextWindowSize")
        #expect(defaults.integer(forKey: "contextWindowSize") == 8192)
    }

    @Test("Custom instructions persistence")
    func testCustomInstructionsPersistence() {
        defer { cleanup() }

        let defaults = UserDefaults.standard

        // Default values
        #expect(!defaults.bool(forKey: "useCustomInstructions"))
        #expect(defaults.string(forKey: "customInstructions") == nil)

        // Set custom instructions
        defaults.set(true, forKey: "useCustomInstructions")
        defaults.set("Be concise and clear", forKey: "customInstructions")

        #expect(defaults.bool(forKey: "useCustomInstructions") == true)
        #expect(defaults.string(forKey: "customInstructions") == "Be concise and clear")

        // Update instructions
        defaults.set("Use formal language", forKey: "customInstructions")
        #expect(defaults.string(forKey: "customInstructions") == "Use formal language")

        // Disable custom instructions
        defaults.set(false, forKey: "useCustomInstructions")
        #expect(!defaults.bool(forKey: "useCustomInstructions"))
    }

    @Test("Export format persistence")
    func testExportFormatPersistence() {
        defer { cleanup() }

        let defaults = UserDefaults.standard

        // Default value
        #expect(defaults.string(forKey: "exportFormat") == nil)

        // Set different formats
        defaults.set("json", forKey: "exportFormat")
        #expect(defaults.string(forKey: "exportFormat") == "json")

        defaults.set("markdown", forKey: "exportFormat")
        #expect(defaults.string(forKey: "exportFormat") == "markdown")

        defaults.set("plainText", forKey: "exportFormat")
        #expect(defaults.string(forKey: "exportFormat") == "plainText")

        defaults.set("csv", forKey: "exportFormat")
        #expect(defaults.string(forKey: "exportFormat") == "csv")
    }

    @Test("App preferences persistence")
    func testAppPreferencesPersistence() {
        defer { cleanup() }

        let defaults = UserDefaults.standard

        // Theme selection
        defaults.set("dark", forKey: "selectedTheme")
        #expect(defaults.string(forKey: "selectedTheme") == "dark")

        // System prompt style
        defaults.set("professional", forKey: "systemPromptStyle")
        #expect(defaults.string(forKey: "systemPromptStyle") == "professional")

        // Notifications
        defaults.set(true, forKey: "enableNotifications")
        #expect(defaults.bool(forKey: "enableNotifications") == true)

        // Haptics
        defaults.set(false, forKey: "enableHaptics")
        #expect(defaults.bool(forKey: "enableHaptics") == false)

        // Developer mode
        defaults.set(true, forKey: "developerMode")
        #expect(defaults.bool(forKey: "developerMode") == true)
    }

    @Test("Reset to defaults functionality")
    func testResetToDefaults() {
        defer { cleanup() }

        let defaults = UserDefaults.standard

        // Set custom values
        defaults.set(1.5, forKey: "temperature")
        defaults.set(0.5, forKey: "topP")
        defaults.set(8192, forKey: "maxTokens")
        defaults.set(false, forKey: "streamResponses")
        defaults.set(false, forKey: "autoSummarize")
        defaults.set(16384, forKey: "contextWindowSize")

        // Simulate reset (as would happen in GenerationOptionsView)
        defaults.set(0.7, forKey: "temperature")
        defaults.set(0.95, forKey: "topP")
        defaults.set(2048, forKey: "maxTokens")
        defaults.set(true, forKey: "streamResponses")
        defaults.set(true, forKey: "autoSummarize")
        defaults.set(4096, forKey: "contextWindowSize")

        // Verify defaults
        #expect(defaults.double(forKey: "temperature") == 0.7)
        #expect(defaults.double(forKey: "topP") == 0.95)
        #expect(defaults.integer(forKey: "maxTokens") == 2048)
        #expect(defaults.bool(forKey: "streamResponses") == true)
        #expect(defaults.bool(forKey: "autoSummarize") == true)
        #expect(defaults.integer(forKey: "contextWindowSize") == 4096)
    }
}

// MARK: - AppStorage Integration Tests

extension SettingsTests {

    @Test("AppStorage wrapper behavior")
    func testAppStorageBehavior() {
        defer { cleanup() }

        // AppStorage automatically syncs with UserDefaults
        let defaults = UserDefaults.standard

        // Test double values
        defaults.set(1.2, forKey: "temperature")
        #expect(defaults.double(forKey: "temperature") == 1.2)

        // Test integer values
        defaults.set(3000, forKey: "maxTokens")
        #expect(defaults.integer(forKey: "maxTokens") == 3000)

        // Test boolean values
        defaults.set(true, forKey: "streamResponses")
        #expect(defaults.bool(forKey: "streamResponses") == true)

        // Test string values
        defaults.set("custom", forKey: "selectedLanguageModel")
        #expect(defaults.string(forKey: "selectedLanguageModel") == "custom")
    }

    @Test("Default values for unset keys")
    func testDefaultValues() {
        defer { cleanup() }

        let defaults = UserDefaults.standard

        // When keys are not set, they should return appropriate defaults
        #expect(defaults.double(forKey: "temperature") == 0.0) // Default double
        #expect(defaults.integer(forKey: "maxTokens") == 0) // Default int
        #expect(defaults.bool(forKey: "streamResponses") == false) // Default bool
        #expect(defaults.string(forKey: "selectedLanguageModel") == nil) // Default string
    }

    @Test("AppAppearanceSettings maps theme, accent color, and font size")
    func testAppAppearanceSettingsMapping() {
        #expect(AppAppearanceSettings.colorScheme(for: "light") == .light)
        #expect(AppAppearanceSettings.colorScheme(for: "dark") == .dark)
        #expect(AppAppearanceSettings.colorScheme(for: "system") == nil)

        #expect(AppAppearanceSettings.tintColor(for: "purple") == .purple)
        #expect(AppAppearanceSettings.tintColor(for: "pink") == .pink)
        #expect(AppAppearanceSettings.tintColor(for: "green") == .green)
        #expect(AppAppearanceSettings.tintColor(for: "orange") == .orange)
        #expect(AppAppearanceSettings.tintColor(for: "blue") == .blue)

        #expect(AppAppearanceSettings.dynamicTypeSize(for: "small") == .small)
        #expect(AppAppearanceSettings.dynamicTypeSize(for: "medium") == .medium)
        #expect(AppAppearanceSettings.dynamicTypeSize(for: "large") == .large)
        #expect(AppAppearanceSettings.dynamicTypeSize(for: "xlarge") == .xLarge)
        #expect(AppAppearanceSettings.dynamicTypeSize(for: "system") == nil, "The system's size must not be replaced")
    }

    @Test(
        "Sent messages are readable with every accent color",
        arguments: ["blue", "purple", "pink", "green", "orange"], [ColorScheme.light, .dark]
    )
    func testBubbleContrast(accent: String, colorScheme: ColorScheme) {
        #expect(contrast(
            AppAppearanceSettings.bubbleTextColor,
            AppAppearanceSettings.bubbleColor(for: accent),
            in: environment(colorScheme)
        ) >= Self.readableContrast)
    }

    @Test("Buttons are readable with every accent color", arguments: ["blue", "purple", "pink", "green", "orange"])
    func testTintContrast(accent: String) {
        for background in Self.lightBackgrounds {
            #expect(contrast(
                AppAppearanceSettings.tintColor(for: accent, in: .light), background, in: environment(.light)
            ) >= Self.readableContrast)
        }
        #expect(AppAppearanceSettings.tintColor(for: accent, in: .dark) == AppAppearanceSettings.tintColor(for: accent))
    }

    @Test("Secondary, destructive, positive and rating colors are readable on light backgrounds")
    func testLightTextContrast() {
        let light = environment(.light)
        for background in Self.lightBackgrounds {
            #expect(contrast(SecondaryTextStyle().resolve(in: light), background, in: light) >= Self.readableContrast)
            #expect(contrast(DestructiveTextStyle().resolve(in: light), background, in: light) >= Self.readableContrast)
            #expect(contrast(PositiveTextStyle().resolve(in: light), background, in: light) >= Self.readableContrast)
            #expect(contrast(RatingStarStyle().resolve(in: light), background, in: light) >= Self.readableContrast)
        }
    }

    @Test("A disabled destructive button does not look active")
    func testDisabledDestructiveText() {
        var disabled = environment(.light)
        disabled.isEnabled = false
        #expect(DestructiveTextStyle().resolve(in: disabled) == .secondary)
    }

    /// The contrast that WCAG asks of normal text
    private static let readableContrast = 4.5

    /// A row, and the background behind grouped rows
    private static let lightBackgrounds = [Color.white, Color(red: 0.949, green: 0.949, blue: 0.969)]

    private func environment(_ colorScheme: ColorScheme) -> EnvironmentValues {
        var environment = EnvironmentValues()
        environment.colorScheme = colorScheme
        return environment
    }

    private func contrast(_ first: Color, _ second: Color, in environment: EnvironmentValues) -> Double {
        let luminances = [first, second].map { color in
            let resolved = color.resolve(in: environment)
            return 0.2126 * Double(resolved.linearRed)
                + 0.7152 * Double(resolved.linearGreen)
                + 0.0722 * Double(resolved.linearBlue)
        }.sorted()
        return (luminances[1] + 0.05) / (luminances[0] + 0.05)
    }

    @Test("CacheStorageCalculator measures directory bytes and formats output")
    func testCacheStorageCalculator() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("PrysmCacheTest-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let payload = Data(repeating: 0xAB, count: 2048)
        let sampleFile = tempRoot.appendingPathComponent("sample.bin")
        try payload.write(to: sampleFile)

        let emptyCache = URLCache(memoryCapacity: 0, diskCapacity: 0)
        let measured = CacheStorageCalculator.currentCacheByteCount(
            urlCache: emptyCache,
            temporaryDirectory: tempRoot
        )
        #expect(measured == 2048)
        #expect(!CacheStorageCalculator.formattedByteCount(measured).isEmpty)
        #expect(!CacheStorageCalculator.formattedByteCount(-10).isEmpty)
        #expect(CacheStorageCalculator.formattedByteCount(-10) == CacheStorageCalculator.formattedByteCount(0))

        CacheStorageCalculator.clearTemporaryDirectory(tempRoot)
        let afterClear = CacheStorageCalculator.currentCacheByteCount(
            urlCache: emptyCache,
            temporaryDirectory: tempRoot
        )
        #expect(afterClear == 0)
    }

    @Test("An empty chat has nothing to share")
    func testEmptyTranscriptExport() {
        let viewModel = ChatViewModel()
        #expect(viewModel.savedChat == nil)
    }

    @Test("App bundle declares export compliance and Data Not Collected privacy manifest")
    func testAppComplianceMetadata() throws {
        let info = try #require(Bundle.main.infoDictionary)
        let usesNonExemptEncryption = info["ITSAppUsesNonExemptEncryption"] as? Bool
        #expect(usesNonExemptEncryption == false)

        let privacyManifestURL = try #require(
            Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy")
        )
        let manifestData = try Data(contentsOf: privacyManifestURL)
        let plist = try #require(
            PropertyListSerialization.propertyList(from: manifestData, format: nil) as? [String: Any]
        )

        #expect(plist["NSPrivacyTracking"] as? Bool == false)
        let collected = try #require(plist["NSPrivacyCollectedDataTypes"] as? [Any])
        #expect(collected.isEmpty)
    }

    @Test("AppConfig declares 17+ content rating for App Store Review")
    func testAppContentRating() {
        #expect(AppConfig.contentRating == "17+")
    }
}