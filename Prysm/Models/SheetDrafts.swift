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

    /// Loads the saved instructions, unless a rebuilt sheet is resuming an edit.
    func beginInstructions(load: () -> InstructionsDraft = { InstructionsDraft.load() }) {
        guard !isEditingInstructions else { return }
        instructions = load()
        isEditingInstructions = true
    }

    func endInstructions() {
        isEditingInstructions = false
    }
}
