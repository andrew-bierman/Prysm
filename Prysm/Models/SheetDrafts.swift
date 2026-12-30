//
//  SheetDrafts.swift
//  Prysm
//

import Observation

/// Unsaved text in the sheets. Kept outside them, because a sheet is rebuilt when its
/// presenter is, for example when a device unfolds.
@Observable
final class SheetDrafts {
    var instructions = InstructionsDraft(useCustomInstructions: false, instructions: "")
    var examplePrompt = ""
    private(set) var isEditingInstructions = false
    private var loadedInstructionsBaseline = InstructionsDraft(useCustomInstructions: false, instructions: "")

    /// Whether the active instructions draft differs from the snapshot loaded when editing began.
    var hasUnsavedInstructionsChanges: Bool {
        isEditingInstructions && instructions != loadedInstructionsBaseline
    }

    /// Loads the saved instructions, unless a rebuilt sheet is resuming an edit.
    func beginInstructions(load: () -> InstructionsDraft = { InstructionsDraft.load() }) {
        guard !isEditingInstructions else { return }
        let loaded = load()
        instructions = loaded
        loadedInstructionsBaseline = loaded
        isEditingInstructions = true
    }

    func endInstructions() {
        if isEditingInstructions {
            isEditingInstructions = false
        }
    }

    func resetExamplePrompt() {
        if !examplePrompt.isEmpty {
            examplePrompt = ""
        }
    }
}
