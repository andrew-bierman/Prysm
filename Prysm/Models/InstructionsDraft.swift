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
nonisolated struct InstructionsDraft: Equatable, Sendable {
    /// Single-pass snapshot of instruction length and context-window budget usage.
    nonisolated struct BudgetMetrics: Equatable, Sendable {
        let characterCount: Int
        let estimatedTokens: Int
        let isTrimmedEmpty: Bool
        let contextShare: Double
        let fillFraction: Double
        let exceedsRecommendedBudget: Bool
    }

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
        guard !instructions.isEmpty else { return "" }
        let utf8 = instructions.utf8
        if let first = utf8.first, let last = utf8.last,
           first > 0x20 && first < 0x80,
           last > 0x20 && last < 0x80 {
            return instructions
        }
        return instructions.trimmingCharacters(in: .whitespacesAndNewlines)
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

    private func contextShare(in contextWindow: Int, tokens: Int) -> Double {
        guard contextWindow > 0 else { return 0 }
        return Double(tokens) / Double(contextWindow)
    }

    /// Fraction of the recommended instruction budget currently used, clamped to `0...1`.
    func budgetFillFraction(in contextWindow: Int) -> Double {
        let trimmed = trimmedInstructions
        guard !trimmed.isEmpty, contextWindow > 0 else { return 0 }
        let share = contextShare(in: contextWindow, tokens: estimateTokens(trimmed))
        let ratio = share / Self.recommendedMaxContextShare
        return min(max(ratio, 0), 1)
    }

    /// Computes character count, token estimate, context share, and budget fill in a single pass.
    func budgetMetrics(in contextWindow: Int) -> BudgetMetrics {
        let trimmed = trimmedInstructions
        let charCount = fastCharacterCount(instructions)
        guard !trimmed.isEmpty else {
            return BudgetMetrics(
                characterCount: charCount,
                estimatedTokens: 0,
                isTrimmedEmpty: true,
                contextShare: 0,
                fillFraction: 0,
                exceedsRecommendedBudget: false
            )
        }
        let tokens = estimateTokens(trimmed)
        let share = contextShare(in: contextWindow, tokens: tokens)
        let fill = contextWindow > 0 ? min(max(share / Self.recommendedMaxContextShare, 0), 1) : 0
        let exceeds = useCustomInstructions && contextWindow > 0 && share > Self.recommendedMaxContextShare
        return BudgetMetrics(
            characterCount: charCount,
            estimatedTokens: tokens,
            isTrimmedEmpty: false,
            contextShare: share,
            fillFraction: fill,
            exceedsRecommendedBudget: exceeds
        )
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

nonisolated let instructionTemplates = InstructionTemplate.presets
