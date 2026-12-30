//
//  InstructionsSheet.swift
//  Prism
//
//  Based on Foundation-Models-Framework-Example
//

import Foundation
import SwiftUI
import FoundationModels

struct InstructionsSheet: View {
    @Binding var isPresented: Bool
    @Environment(SheetDrafts.self) private var drafts
    @AppStorage("contextWindowSize") private var contextWindowSize = GenerationLimits.defaultContextWindow
    @FocusState private var isTextFieldFocused: Bool

    private let samplePrompts = [
        ("Professional", "Please provide clear, professional responses with a formal tone."),
        ("Creative", "Be creative and imaginative in your responses. Use metaphors and vivid descriptions."),
        ("Concise", "Keep responses brief and to the point. Avoid unnecessary elaboration."),
        ("Teacher", "Explain concepts clearly as if teaching. Break down complex ideas into simple parts."),
        ("Friendly", "Be warm and conversational. Use a casual, friendly tone."),
        ("Technical", "Provide detailed technical explanations with precision and accuracy.")
    ]

    private var draft: InstructionsDraft { drafts.instructions }

    private var draftBinding: Binding<InstructionsDraft> {
        Bindable(drafts).instructions
    }

    var body: some View {
        NavigationStack {
            Form {
                toggleSection

                if draft.useCustomInstructions {
                    editorSection
                    samplesSection
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Custom Instructions")
#if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
#endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") {
                        isPresented = false
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", systemImage: "checkmark") {
                        saveInstructions()
                    }
                    .fontWeight(.semibold)
                }
            }
            .disablesVerticalToolbar()
        }
        .onAppear {
            drafts.beginInstructions()
            if draft.useCustomInstructions && draft.instructions.isEmpty {
                isTextFieldFocused = true
            }
        }
#if os(macOS)
        .frame(minWidth: 480, minHeight: 520)
#endif
    }

    private var toggleSection: some View {
        Section {
            Toggle("Enable Custom Instructions", isOn: draftBinding.useCustomInstructions)
        } footer: {
            Text("Your custom instructions are included with every message you send, so responses follow your preferences.")
        }
    }

    private var effectiveContextWindow: Int {
        max(1024, contextWindowSize)
    }

    private var editorSection: some View {
        Section {
            TextEditor(text: draftBinding.instructions)
                .focused($isTextFieldFocused)
                .frame(minHeight: 120)
                .accessibilityLabel("Your Instructions")

            if !draft.instructions.isEmpty {
                Button("Clear Instructions", systemImage: "xmark.circle") {
                    drafts.instructions.instructions = ""
                }
                .foregroundStyle(.secondaryText)
            }
        } header: {
            Text("Your Instructions")
                .textCase(nil)
        } footer: {
            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                Text("\(draft.instructions.count) characters · ~\(draft.estimatedTokens) tokens")
                    .monospacedDigit()
                if draft.exceedsRecommendedBudget(in: effectiveContextWindow) {
                    Text("Long instructions reduce the context left for earlier messages.")
                        .foregroundStyle(.destructiveText)
                }
            }
        }
    }

    private var samplesSection: some View {
        Section {
            ForEach(samplePrompts, id: \.0) { sample in
                let isSelected = draft.trimmedInstructions == sample.1
                Button {
                    drafts.instructions.instructions = sample.1
                } label: {
                    HStack {
                        Text(sample.0)
                        Spacer()
                        if isSelected {
                            Image(systemName: "checkmark")
                                .foregroundStyle(.tint)
                                .accessibilityHidden(true)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(sample.0)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        } header: {
            Text("Sample Instructions")
                .textCase(nil)
        }
    }

    private func saveInstructions() {
        draft.save()
        isPresented = false
    }
}

#Preview {
    InstructionsSheet(isPresented: .constant(true))
        .environment(SheetDrafts())
}
