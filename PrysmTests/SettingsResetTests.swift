//
//  SettingsResetTests.swift
//  PrysmTests
//
//  Tests for SettingsReset's "Reset All Settings" contract
//

import Testing
import Foundation
import FoundationModels
@testable import Prysm

@MainActor
struct SettingsResetTests {
    private static let expectedKeys: Set<String> = [
        "appearanceMode",
        "accentColor",
        "fontSize",
        "useBaseInstructions",
        "useCustomInstructions",
        "customInstructions",
        "temperature",
        "maxTokens",
        "streamResponses",
        "autoSummarize",
        "contextWindowSize",
        "enabledToolsData",
        "selectedLanguageModel"
    ]

    private func withIsolatedDefaults(_ body: (UserDefaults) throws -> Void) rethrows {
        let suiteName = "Prysm.SettingsResetTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }
        try body(defaults)
    }

    @Test("Reset contract covers exactly the expected settings keys")
    func testResetContractKeys() {
        #expect(Set(SettingsReset.defaults.keys) == Self.expectedKeys)
        #expect(!SettingsReset.defaults.keys.contains("hasSeenWelcome"))
        #expect(!SettingsReset.defaults.keys.contains("enabledTools"))
    }

    @Test("Reset restores every setting to its documented default")
    func testResetRestoresAllDefaults() {
        withIsolatedDefaults { defaults in
            // Seed every key with a non-default value
            defaults.set("dark", forKey: "appearanceMode")
            defaults.set("purple", forKey: "accentColor")
            defaults.set("xlarge", forKey: "fontSize")
            defaults.set(false, forKey: "useBaseInstructions")
            defaults.set(true, forKey: "useCustomInstructions")
            defaults.set("Always answer in French", forKey: "customInstructions")
            defaults.set(1.5, forKey: "temperature")
            defaults.set(8192, forKey: "maxTokens")
            defaults.set(false, forKey: "streamResponses")
            defaults.set(false, forKey: "autoSummarize")
            defaults.set(16384, forKey: "contextWindowSize")
            let customTools = try! JSONEncoder().encode(["translator"])
            defaults.set(customTools, forKey: "enabledToolsData")
            defaults.set("cloudPro", forKey: "selectedLanguageModel")
            defaults.set(0.5, forKey: "topP")
            defaults.set(true, forKey: "hasSeenWelcome")
            defaults.set("keep-me", forKey: "unrelatedSetting")

            SettingsReset.resetAll(in: defaults)

            #expect(defaults.string(forKey: "appearanceMode") == "system")
            #expect(defaults.string(forKey: "accentColor") == "blue")
            #expect(defaults.string(forKey: "fontSize") == "medium")
            #expect(defaults.bool(forKey: "useBaseInstructions") == true)
            #expect(defaults.bool(forKey: "useCustomInstructions") == false)
            #expect(defaults.string(forKey: "customInstructions") == "")
            #expect(defaults.double(forKey: "temperature") == 0.7)
            #expect(defaults.integer(forKey: "maxTokens") == 2048)
            #expect(defaults.bool(forKey: "streamResponses") == true)
            #expect(defaults.bool(forKey: "autoSummarize") == true)
            #expect(defaults.integer(forKey: "contextWindowSize") == 4096)
            #expect(defaults.string(forKey: "selectedLanguageModel") == "default")

            let toolsData = defaults.data(forKey: "enabledToolsData")
            #expect(toolsData == (try? JSONEncoder().encode(["codeFormatter", "summarizer", "translator"])))
            let tools = toolsData.flatMap { try? JSONDecoder().decode([String].self, from: $0) }
            #expect(tools == ["codeFormatter", "summarizer", "translator"])
            #expect(Set(tools ?? []) == Set(["summarizer", "translator", "codeFormatter"]))

            // Legacy key cleaned up
            #expect(defaults.object(forKey: "topP") == nil)

            // Onboarding flag and unrelated keys are untouched
            #expect(defaults.bool(forKey: "hasSeenWelcome") == true)
            #expect(defaults.string(forKey: "unrelatedSetting") == "keep-me")
        }
    }

    @Test("Reset leaves instruction settings at defaults so a non-empty chat confirms before applying")
    func testInstructionChangePolicyAfterReset() {
        withIsolatedDefaults { defaults in
            defaults.set(true, forKey: "useCustomInstructions")
            defaults.set("Always answer in French", forKey: "customInstructions")
            defaults.set(false, forKey: "useBaseInstructions")

            SettingsReset.resetAll(in: defaults)

            let draft = InstructionsDraft.load(from: defaults)
            #expect(draft == InstructionsDraft(useCustomInstructions: false, instructions: ""))
            #expect(defaults.bool(forKey: "useBaseInstructions") == true)

            let prompt = Transcript.Prompt(
                id: "p1",
                segments: [.text(Transcript.TextSegment(content: "Hello there"))]
            )
            let transcript = Transcript(entries: [.prompt(prompt)])
            let chatWithHistory = ChatViewModel(session: LanguageModelSession(transcript: transcript))
            let originalSession = chatWithHistory.session
            #expect(InstructionChangePolicy.apply(to: chatWithHistory) == .needsConfirmation)
            #expect(chatWithHistory.session === originalSession)

            let emptyChat = ChatViewModel()
            #expect(InstructionChangePolicy.apply(to: emptyChat) == .applied)
        }
    }

    @Test("Every declared reset key is written to the store")
    func testEveryDeclaredKeyIsWritten() {
        withIsolatedDefaults { defaults in
            // Seed a sentinel for each key so any key the reset skips keeps the sentinel.
            for key in SettingsReset.defaults.keys {
                defaults.set("sentinel", forKey: key)
            }

            SettingsReset.resetAll(in: defaults)

            for key in SettingsReset.defaults.keys {
                #expect(defaults.object(forKey: key) != nil, "Reset did not write \(key)")
                if let value = defaults.string(forKey: key) {
                    #expect(value != "sentinel", "Reset left sentinel value for \(key)")
                }
            }
        }
    }
}
