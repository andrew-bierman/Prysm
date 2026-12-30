//
//  InstructionsChangeTests.swift
//  PrysmTests
//
//  Testing instruction change handling and the custom instructions sheet draft
//

import Testing
import Foundation
import FoundationModels
@testable import Prysm

@MainActor
struct InstructionsChangeTests {

    private func makeViewModelWithHistory() -> ChatViewModel {
        let prompt = Transcript.Prompt(
            id: "p1",
            segments: [.text(Transcript.TextSegment(content: "Hello there"))]
        )
        let transcript = Transcript(entries: [.prompt(prompt)])
        return ChatViewModel(transcript: transcript)
    }

    private func makeDraftDefaults() -> (suiteName: String, defaults: UserDefaults) {
        let suiteName = "PrysmTests.InstructionsDraft.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return (suiteName, defaults)
    }

    @Test("applyInstructionsIfEmpty leaves the session alone when history exists")
    func testApplyInstructionsIfEmptyWithHistory() async {
        let viewModel = makeViewModelWithHistory()
        let originalSession = viewModel.session

        #expect(viewModel.hasConversationHistory)
        #expect(!viewModel.applyInstructionsIfEmpty())
        #expect(viewModel.session === originalSession)
        #expect(viewModel.hasConversationHistory)
    }

    @Test("Applying instructions with history asks for confirmation and keeps the session on decline")
    func testInstructionChangeAsksAndDeclinesWithHistory() async {
        let viewModel = makeViewModelWithHistory()
        let originalSession = viewModel.session

        let outcome = InstructionChangePolicy.apply(to: viewModel)
        #expect(outcome == .needsConfirmation)
        #expect(viewModel.session === originalSession)

        InstructionChangePolicy.resolve(.keepCurrentChat, for: viewModel)
        #expect(viewModel.session === originalSession)
        #expect(viewModel.hasConversationHistory)
    }

    @Test("Confirming the instruction change alert refreshes the session")
    func testInstructionChangeConfirmStartsNewChat() async {
        let viewModel = makeViewModelWithHistory()
        let originalSession = viewModel.session

        let outcome = InstructionChangePolicy.apply(to: viewModel)
        #expect(outcome == .needsConfirmation)

        InstructionChangePolicy.resolve(.startNewChat, for: viewModel)
        #expect(viewModel.session !== originalSession)
        #expect(!viewModel.hasConversationHistory)
    }

    @Test("Instruction changes apply immediately when there is no conversation history")
    func testInstructionChangeAppliesImmediatelyWhenEmpty() async {
        let viewModel = ChatViewModel()
        let originalSession = viewModel.session

        #expect(InstructionChangePolicy.apply(to: viewModel) == .applied)
        #expect(viewModel.session !== originalSession)
    }

    @Test("No instruction change leaves the session untouched")
    func testNoInstructionChangeLeavesSessionAlone() async {
        let viewModel = ChatViewModel()
        let originalSession = viewModel.session

        #expect(InstructionChangePolicy.apply(hasChanges: false, to: viewModel) == .unchanged)
        #expect(viewModel.session === originalSession)
    }

    @Test("Editing an instructions draft does not persist until saved")
    func testInstructionsDraftCancelDoesNotPersist() async throws {
        let (suiteName, defaults) = makeDraftDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        defaults.set(false, forKey: InstructionsDraft.useCustomInstructionsKey)
        defaults.set("Be brief", forKey: InstructionsDraft.customInstructionsKey)

        var draft = InstructionsDraft.load(from: defaults)
        draft.useCustomInstructions = true
        draft.instructions = "  Be concise  "

        // Cancelling the sheet discards the draft without touching persisted settings.
        #expect(!defaults.bool(forKey: InstructionsDraft.useCustomInstructionsKey))
        #expect(defaults.string(forKey: InstructionsDraft.customInstructionsKey) == "Be brief")
        #expect(InstructionsDraft.load(from: defaults) != draft)
    }

    @Test("Reset changes the instruction snapshot when custom instructions were active")
    func testResetChangesSnapshotWithCustomInstructions() async {
        let (suiteName, defaults) = makeDraftDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        defaults.set(true, forKey: "useBaseInstructions")
        defaults.set(true, forKey: "useCustomInstructions")
        defaults.set("Always answer in French", forKey: "customInstructions")
        let before = InstructionsSnapshot.load(from: defaults)

        SettingsReset.resetAll(in: defaults)
        let after = InstructionsSnapshot.load(from: defaults)

        #expect(before == InstructionsSnapshot(useBase: true, useCustom: true, text: "Always answer in French"))
        #expect(before != after)
        #expect(after == InstructionsSnapshot(useBase: true, useCustom: false, text: ""))
    }

    @Test("Reset changes the instruction snapshot when base instructions were disabled")
    func testResetChangesSnapshotWithBaseInstructions() async {
        let (suiteName, defaults) = makeDraftDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        defaults.set(false, forKey: "useBaseInstructions")
        let before = InstructionsSnapshot.load(from: defaults)

        SettingsReset.resetAll(in: defaults)
        let after = InstructionsSnapshot.load(from: defaults)

        #expect(before == InstructionsSnapshot(useBase: false, useCustom: false, text: ""))
        #expect(before != after)
        #expect(after == InstructionsSnapshot(useBase: true, useCustom: false, text: ""))
    }

    @Test("Reset leaves the instruction snapshot unchanged when settings are already default")
    func testResetLeavesDefaultSnapshotEqual() async {
        let (suiteName, defaults) = makeDraftDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let before = InstructionsSnapshot.load(from: defaults)

        SettingsReset.resetAll(in: defaults)
        let after = InstructionsSnapshot.load(from: defaults)

        #expect(before == InstructionsSnapshot(useBase: true, useCustom: false, text: ""))
        #expect(before == after)
    }

    @Test("Snapshot detects custom instruction text changes")
    func testSnapshotDetectsTextChange() async {
        let (suiteName, defaults) = makeDraftDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        defaults.set(true, forKey: "useCustomInstructions")
        defaults.set("Be brief", forKey: "customInstructions")
        let brief = InstructionsSnapshot.load(from: defaults)

        defaults.set("Be detailed", forKey: "customInstructions")
        let detailed = InstructionsSnapshot.load(from: defaults)

        #expect(brief == InstructionsSnapshot(useBase: true, useCustom: true, text: "Be brief"))
        #expect(detailed == InstructionsSnapshot(useBase: true, useCustom: true, text: "Be detailed"))
        #expect(brief != detailed)
    }

    @Test("Saving an instructions draft persists the toggle and trimmed text")
    func testInstructionsDraftSavePersists() async throws {
        let (suiteName, defaults) = makeDraftDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        var draft = InstructionsDraft.load(from: defaults)
        #expect(draft == InstructionsDraft(useCustomInstructions: false, instructions: ""))

        draft.useCustomInstructions = true
        draft.instructions = "  Be concise  \n"
        draft.save(to: defaults)

        #expect(defaults.bool(forKey: InstructionsDraft.useCustomInstructionsKey))
        #expect(defaults.string(forKey: InstructionsDraft.customInstructionsKey) == "Be concise")
        #expect(InstructionsDraft.load(from: defaults) == InstructionsDraft(useCustomInstructions: true, instructions: "Be concise"))
    }

    @Test("InstructionsDraft estimates tokens and flags instructions exceeding the context budget")
    func testInstructionsDraftTokenBudget() {
        let empty = InstructionsDraft(useCustomInstructions: true, instructions: "   \n ")
        #expect(empty.trimmedInstructions.isEmpty)
        #expect(empty.estimatedTokens == 0)
        #expect(empty.contextShare(in: 4096) == 0)
        #expect(!empty.exceedsRecommendedBudget(in: 4096))

        let concise = InstructionsDraft(useCustomInstructions: true, instructions: "  Answer concisely in bullet points.  ")
        #expect(concise.estimatedTokens > 0)
        #expect(!concise.exceedsRecommendedBudget(in: 4096))

        // ~1,800 characters (~400 tokens) exceeds 35% of a 1,024-token window (~358 tokens),
        // but only warns when custom instructions are enabled.
        let oversizedText = String(repeating: "Detailed rule. ", count: 120)
        var oversized = InstructionsDraft(useCustomInstructions: true, instructions: oversizedText)
        #expect(oversized.exceedsRecommendedBudget(in: 1024))
        #expect(!oversized.exceedsRecommendedBudget(in: 8192))

        oversized.useCustomInstructions = false
        #expect(!oversized.exceedsRecommendedBudget(in: 1024))
    }
}
