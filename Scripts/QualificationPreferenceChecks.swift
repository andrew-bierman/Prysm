import Foundation

@main struct QualificationPreferenceChecks {
    @MainActor static func main() {
        let a = PrysmPreferences.qualificationStore(UUID())
        let b = PrysmPreferences.qualificationStore(UUID())
        precondition(!a.bool(forKey: "useCustomInstructions"))
        precondition(a.string(forKey: "customInstructions") == "")
        a.set("synthetic private instruction", forKey: "customInstructions")
        precondition(b.string(forKey: "customInstructions") == "")
        a.set(["translator", "summarizer"], forKey: "enabledTools")
        b.set(["sentinel"], forKey: "enabledTools")
        PrysmPreferences.migrateEnabledTools(in: a)
        precondition(a.object(forKey: "enabledTools") == nil)
        let migrated = try! JSONDecoder().decode([String].self, from: a.data(forKey: "enabledToolsData")!)
        precondition(migrated == ["summarizer", "translator"])
        precondition(b.array(forKey: "enabledTools") as? [String] == ["sentinel"])
        let existing = try! JSONEncoder().encode(["kept"])
        b.set(existing, forKey: "enabledToolsData")
        PrysmPreferences.migrateEnabledTools(in: b)
        precondition(b.data(forKey: "enabledToolsData") == existing)
        precondition(b.object(forKey: "enabledTools") == nil)
        PrysmPreferences.migrateEnabledTools(in: b)
        precondition(b.data(forKey: "enabledToolsData") == existing)
        print("PASS: synthetic defaults; two-suite isolation; migration; preserve existing data; idempotence")
    }
}
