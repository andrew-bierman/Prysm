import Foundation

/// One store for SwiftUI wrappers and direct preference access.
@MainActor
enum PrysmPreferences {
    static let store: UserDefaults = {
#if DEBUG
        if let run = ProcessInfo.processInfo.environment["PRYSM_QUALIFICATION_RUN"] {
            precondition(Bundle.main.bundleIdentifier == "local.prysm.qualification.mac",
                         "Qualification must use its separate app/container identity")
            guard let identifier = UUID(uuidString: run) else {
                preconditionFailure("Qualification requires a unique UUID")
            }
            return qualificationStore(identifier)
        }
#endif
        return .standard
    }()

#if DEBUG
    static func qualificationStore(_ run: UUID) -> UserDefaults {
        let defaults = UserDefaults(suiteName: "local.prysm.qualification.preferences." + run.uuidString)!
        // Explicit synthetic inputs prevent inherited/global preferences affecting AI prompts.
        defaults.set(false, forKey: "useCustomInstructions")
        defaults.set("", forKey: "customInstructions")
        defaults.set(true, forKey: "useBaseInstructions")
        defaults.set(0.7, forKey: "temperature")
        defaults.set(128, forKey: "maxTokens")
        defaults.set(false, forKey: "streamResponses")
        defaults.set(false, forKey: "autoSummarize")
        defaults.set(4096, forKey: "contextWindowSize")
        defaults.set(true, forKey: "hasSeenWelcome")
        return defaults
    }
#endif

    static func migrateEnabledTools(in defaults: UserDefaults) {
        guard let legacy = defaults.array(forKey: "enabledTools") as? [String] else { return }
        if defaults.data(forKey: "enabledToolsData") == nil,
           let data = try? JSONEncoder().encode(legacy.sorted()) {
            defaults.set(data, forKey: "enabledToolsData")
        }
        defaults.removeObject(forKey: "enabledTools")
    }
}
