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
        return ChatViewModel(session: LanguageModelSession(transcript: transcript))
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
}
