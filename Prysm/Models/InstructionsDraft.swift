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
    /// Recommended ceiling relative to the context window so half-window history keeps room.
    static let recommendedMaxContextShare = 0.35

    init(useCustomInstructions: Bool, instructions: String) {
        self.useCustomInstructions = useCustomInstructions
        self.instructions = instructions
    }

    var trimmedInstructions: String {
        instructions.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var estimatedTokens: Int {
        estimateTokens(trimmedInstructions)
    }

    func contextShare(in contextWindow: Int) -> Double {
        guard contextWindow > 0 else { return 0 }
        return Double(estimatedTokens) / Double(contextWindow)
    }

    func exceedsRecommendedBudget(in contextWindow: Int) -> Bool {
        guard useCustomInstructions, !trimmedInstructions.isEmpty, contextWindow > 0 else {
            return false
        }
        return contextShare(in: contextWindow) > Self.recommendedMaxContextShare
    }

    static func load(from defaults: UserDefaults = .standard) -> InstructionsDraft {
        InstructionsDraft(
            useCustomInstructions: defaults.bool(forKey: useCustomInstructionsKey),
            instructions: defaults.string(forKey: customInstructionsKey) ?? ""
        )
    }

    func save(to defaults: UserDefaults = .standard) {
        defaults.set(useCustomInstructions, forKey: Self.useCustomInstructionsKey)
        defaults.set(trimmedInstructions, forKey: Self.customInstructionsKey)
    }
}
