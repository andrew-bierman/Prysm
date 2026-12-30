//
//  SettingsReset.swift
//  Prism
//
//  Single source of truth for "Reset All Settings".
//

import Foundation

/// Resets every persisted user setting to its documented default.
///
/// `hasSeenWelcome` is intentionally excluded: onboarding is not a setting.
enum SettingsReset {
    /// Default values for the Generation Options screen, shared between Reset All Settings
    /// and GenerationOptionsView's local reset action.
    static let generationOptionDefaults: [String: Any] = [
        "temperature": GenerationLimits.defaultTemperature,
        "maxTokens": GenerationLimits.defaultResponseLength,
        "streamResponses": GenerationLimits.defaultStreamResponses,
        "autoSummarize": GenerationLimits.defaultAutoSummarize,
        "contextWindowSize": GenerationLimits.defaultContextWindow
    ]

    /// Every setting key that "Reset All Settings" resets, mapped to its default value.
    static let defaults: [String: Any] = [
        "appearanceMode": "system",
        "accentColor": "blue",
        "fontSize": "system",
        "useBaseInstructions": true,
        "useCustomInstructions": false,
        "customInstructions": "",
        "temperature": GenerationLimits.defaultTemperature,
        "maxTokens": GenerationLimits.defaultResponseLength,
        "streamResponses": GenerationLimits.defaultStreamResponses,
        "autoSummarize": GenerationLimits.defaultAutoSummarize,
        "contextWindowSize": GenerationLimits.defaultContextWindow,
        "selectedLanguageModel": "default"
    ]

    static func resetGenerationOptions(in defaults: UserDefaults = .standard) {
        for (key, value) in generationOptionDefaults {
            defaults.set(value, forKey: key)
        }
        // Clean up legacy topP key.
        defaults.removeObject(forKey: "topP")
    }

    static func resetAll(in defaults: UserDefaults = .standard) {
        for (key, value) in Self.defaults {
            defaults.set(value, forKey: key)
        }
        // Clean up legacy topP key, matching GenerationOptionsView's reset.
        defaults.removeObject(forKey: "topP")
        // Clean up legacy tools keys; the Tools UI is hidden until tools are wired up.
        defaults.removeObject(forKey: "enabledTools")
        defaults.removeObject(forKey: "enabledToolsData")
    }
}
