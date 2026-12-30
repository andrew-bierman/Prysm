//
//  GenerationOptionsAndResetTests.swift
//  PrysmTests
//

import Foundation
import Testing
@testable import Prysm

@MainActor
struct GenerationOptionsAndResetTests {
    @Test("SettingsReset.resetGenerationOptions resets generation keys and cleans legacy topP without touching appearance")
    func testResetGenerationOptionsScoped() throws {
        let suite = "com.andrewbierman.prysm.tests.genopts.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        defaults.set("dark", forKey: "appearanceMode")
        defaults.set(true, forKey: "hasSeenWelcome")
        defaults.set(1.4, forKey: "temperature")
        defaults.set(512, forKey: "maxTokens")
        defaults.set(false, forKey: "streamResponses")
        defaults.set(false, forKey: "autoSummarize")
        defaults.set(8192, forKey: "contextWindowSize")
        defaults.set(0.95, forKey: "topP")

        SettingsReset.resetGenerationOptions(in: defaults)

        #expect(defaults.double(forKey: "temperature") == 0.7)
        #expect(defaults.integer(forKey: "maxTokens") == 2048)
        #expect(defaults.bool(forKey: "streamResponses") == true)
        #expect(defaults.bool(forKey: "autoSummarize") == true)
        #expect(defaults.integer(forKey: "contextWindowSize") == 4096)
        #expect(defaults.object(forKey: "topP") == nil)
        #expect(defaults.string(forKey: "appearanceMode") == "dark")
        #expect(defaults.bool(forKey: "hasSeenWelcome") == true)
    }

    @Test("GenerationOptionsFormatting classifies creativity bands and formats accessible values")
    func testGenerationOptionsFormatting() {
        #expect(GenerationOptionsFormatting.creativityLabel(for: 0.0) == "Focused")
        #expect(GenerationOptionsFormatting.creativityLabel(for: 0.3) == "Focused")
        #expect(GenerationOptionsFormatting.creativityLabel(for: 0.7) == "Balanced")
        #expect(GenerationOptionsFormatting.creativityLabel(for: 1.2) == "Creative")

        #expect(GenerationOptionsFormatting.temperatureAccessibilityValue(0.7).contains("Balanced"))
        #expect(GenerationOptionsFormatting.temperatureAccessibilityValue(0.2).contains("Focused"))
        #expect(GenerationOptionsFormatting.temperatureAccessibilityValue(1.5).contains("Creative"))

        let displayBalanced = GenerationOptionsFormatting.temperatureDisplayValue(0.7)
        #expect(displayBalanced.hasPrefix("Balanced · "))
        #expect(displayBalanced.contains(0.7.formatted(.number.precision(.fractionLength(1)))))
        #expect(GenerationOptionsFormatting.temperatureDisplayValue(0.2).hasPrefix("Focused · "))
        #expect(GenerationOptionsFormatting.temperatureDisplayValue(1.4).hasPrefix("Creative · "))
    }
}
