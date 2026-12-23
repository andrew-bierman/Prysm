//
//  InstructionChangeAlert.swift
//  Prism
//
//  Shared handling for instruction changes made while a chat is in progress
//

import Foundation
import SwiftUI

/// Snapshot of the persisted instruction settings used to detect changes.
struct InstructionsSnapshot: Equatable {
    var useBase: Bool
    var useCustom: Bool
    var text: String

    init(useBase: Bool = true, useCustom: Bool, text: String) {
        self.useBase = useBase
        self.useCustom = useCustom
        self.text = text
    }

    /// Reads the persisted instruction settings from `defaults`.
    static func load(from defaults: UserDefaults = .standard) -> InstructionsSnapshot {
        InstructionsSnapshot(
            useBase: defaults.object(forKey: "useBaseInstructions") as? Bool ?? true,
            useCustom: defaults.bool(forKey: "useCustomInstructions"),
            text: defaults.string(forKey: "customInstructions") ?? ""
        )
    }
}

/// What happened when instruction settings changed.
enum InstructionChangeOutcome: Equatable {
    case unchanged
    case applied
    case needsConfirmation
}

/// The user's response to the "Apply New Instructions?" alert.
enum InstructionChangeDecision {
    case keepCurrentChat
    case startNewChat
}

@MainActor
enum InstructionChangePolicy {
    /// Applies instruction changes immediately when the conversation is empty.
    /// Otherwise reports that the user must confirm starting a new chat.
    static func apply(hasChanges: Bool = true, to viewModel: ChatViewModel) -> InstructionChangeOutcome {
        guard hasChanges else { return .unchanged }
        return viewModel.applyInstructionsIfEmpty() ? .applied : .needsConfirmation
    }

    /// Resolves the confirmation alert. Declining leaves the current session alone.
    static func resolve(_ decision: InstructionChangeDecision, for viewModel: ChatViewModel) {
        switch decision {
        case .keepCurrentChat:
            break
        case .startNewChat:
            viewModel.refreshSession()
        }
    }
}

/// Presents the shared "Apply New Instructions?" confirmation.
struct InstructionChangeAlertModifier: ViewModifier {
    let viewModel: ChatViewModel
    @Binding var isPresented: Bool

    func body(content: Content) -> some View {
        content.alert("Apply New Instructions?", isPresented: $isPresented) {
            Button("Keep Current Chat", role: .cancel) {
                InstructionChangePolicy.resolve(.keepCurrentChat, for: viewModel)
            }
            Button("Start New Chat", role: .destructive) {
                InstructionChangePolicy.resolve(.startNewChat, for: viewModel)
            }
        } message: {
            Text("Changing instructions requires starting a new chat. Keep your current conversation or start fresh with the updated instructions.")
        }
    }
}

extension View {
    func instructionChangeAlert(viewModel: ChatViewModel, isPresented: Binding<Bool>) -> some View {
        modifier(InstructionChangeAlertModifier(viewModel: viewModel, isPresented: isPresented))
    }
}
