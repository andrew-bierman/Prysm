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

    /// Fraction of the recommended instruction budget currently used, clamped to `0...1`.
    func budgetFillFraction(in contextWindow: Int) -> Double {
        guard !trimmedInstructions.isEmpty, contextWindow > 0 else { return 0 }
        let ratio = contextShare(in: contextWindow) / Self.recommendedMaxContextShare
        return min(max(ratio, 0), 1)
    }

    /// The built-in preset matching the trimmed draft text, if any.
    var matchingTemplate: InstructionTemplate? {
        let trimmed = trimmedInstructions
        guard !trimmed.isEmpty else { return nil }
        return InstructionTemplate.presets.first { $0.instructions == trimmed }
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

/// Shared custom-instruction presets used by both the Assistant tab and InstructionsSheet.
nonisolated struct InstructionTemplate: Identifiable, Equatable, Sendable {
    let name: String
    let icon: String
    let description: String
    let instructions: String

    var id: String { name }

    static let presets: [InstructionTemplate] = [
        InstructionTemplate(
            name: "Professional",
            icon: "briefcase.fill",
            description: "Formal and detailed",
            instructions: "Please provide clear, professional responses with a formal tone."
        ),
        InstructionTemplate(
            name: "Creative",
            icon: "paintbrush.fill",
            description: "Imaginative and engaging",
            instructions: "Be creative and imaginative in your responses. Use metaphors and vivid descriptions."
        ),
        InstructionTemplate(
            name: "Concise",
            icon: "text.line.first.and.arrowtriangle.forward",
            description: "Brief and to the point",
            instructions: "Keep responses brief and to the point. Avoid unnecessary elaboration."
        ),
        InstructionTemplate(
            name: "Teacher",
            icon: "graduationcap.fill",
            description: "Educational approach",
            instructions: "Explain concepts clearly as if teaching. Break down complex ideas into simple parts."
        ),
        InstructionTemplate(
            name: "Friendly",
            icon: "face.smiling.fill",
            description: "Warm and conversational",
            instructions: "Be warm and conversational. Use a casual, friendly tone."
        ),
        InstructionTemplate(
            name: "Technical",
            icon: "chevron.left.forwardslash.chevron.right",
            description: "Detailed technical focus",
            instructions: "Provide detailed technical explanations with precision and accuracy."
        )
    ]
}

let instructionTemplates = InstructionTemplate.presets
