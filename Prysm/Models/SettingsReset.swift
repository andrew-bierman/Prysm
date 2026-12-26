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
    /// Every setting key that "Reset All Settings" resets, mapped to its default value.
    static let defaults: [String: Any] = [
        "appearanceMode": "system",
        "accentColor": "blue",
        "fontSize": "system",
        "useBaseInstructions": true,
        "useCustomInstructions": false,
        "customInstructions": "",
        "temperature": 0.7,
        "maxTokens": 2048,
        "streamResponses": true,
        "autoSummarize": true,
        "contextWindowSize": 4096,
        "selectedLanguageModel": "default"
    ]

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
