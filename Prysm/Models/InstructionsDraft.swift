//
//  InstructionsDraft.swift
//  Prism
//
//  Local editing state for the custom instructions sheet
//

import Foundation

/// Local, editable copy of the custom-instructions settings.
///
/// Edits stay in the draft until the user taps Save. Cancelling the sheet drops
/// the draft, leaving the persisted toggle and text untouched.
struct InstructionsDraft: Equatable {
    var useCustomInstructions: Bool
    var instructions: String

    static let useCustomInstructionsKey = "useCustomInstructions"
    static let customInstructionsKey = "customInstructions"

    init(useCustomInstructions: Bool, instructions: String) {
        self.useCustomInstructions = useCustomInstructions
        self.instructions = instructions
    }

    static func load(from defaults: UserDefaults = .standard) -> InstructionsDraft {
        InstructionsDraft(
            useCustomInstructions: defaults.bool(forKey: useCustomInstructionsKey),
            instructions: defaults.string(forKey: customInstructionsKey) ?? ""
        )
    }

    func save(to defaults: UserDefaults = .standard) {
        defaults.set(useCustomInstructions, forKey: Self.useCustomInstructionsKey)
        defaults.set(
            instructions.trimmingCharacters(in: .whitespacesAndNewlines),
            forKey: Self.customInstructionsKey
        )
    }
}
