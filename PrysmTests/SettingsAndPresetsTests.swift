//
//  SettingsAndPresetsTests.swift
//  PrysmTests
//

import Foundation
import Testing
@testable import Prysm

@MainActor
struct SettingsAndPresetsTests {
    @Test("GenerationOptionsFormatting.creativityPresets match their own creativity bands within default limits")
    func testCreativityPresetsMatchBands() {
        let limits = GenerationLimits(contextSize: 4096)
        #expect(GenerationOptionsFormatting.creativityPresets.count == 3)

        for preset in GenerationOptionsFormatting.creativityPresets {
            #expect(limits.temperatures.contains(preset.temperature))
            #expect(GenerationOptionsFormatting.creativityLabel(for: preset.temperature) == preset.label)
        }
    }

    @Test("GenerationOptionsFormatting.summary clamps inputs and formats creativity band with token cap")
    func testSummaryFormattingAndClamping() {
        let limits = GenerationLimits(contextSize: 4096)

        #expect(
            GenerationOptionsFormatting.summary(temperature: 0.2, maxTokens: 1024, limits: limits)
                == "Focused · 1024 max"
        )
        #expect(
            GenerationOptionsFormatting.summary(temperature: 0.7, maxTokens: 2048, limits: limits)
                == "Balanced · 2048 max"
        )
        #expect(
            GenerationOptionsFormatting.summary(temperature: 1.5, maxTokens: 99_999, limits: limits)
                == "Creative · \(limits.responseLengths.upperBound) max"
        )
        #expect(
            GenerationOptionsFormatting.summary(temperature: -5.0, maxTokens: 1, limits: limits)
                == "Focused · \(limits.responseLengths.lowerBound) max"
        )
    }
}
