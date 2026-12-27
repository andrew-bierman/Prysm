//
//  InstructionsSheet.swift
//  Prism
//
//  Based on Foundation-Models-Framework-Example
//

import SwiftUI
import FoundationModels

struct InstructionsSheet: View {
    @Binding var isPresented: Bool
    @Environment(SheetDrafts.self) private var drafts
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

    private var editorSection: some View {
        Section {
            TextEditor(text: draftBinding.instructions)
                .focused($isTextFieldFocused)
                .frame(minHeight: 120)
                .accessibilityLabel("Your Instructions")
        } header: {
            Text("Your Instructions")
                .textCase(nil)
        } footer: {
            Text("\(draft.instructions.count) characters")
        }
    }

    private var samplesSection: some View {
        Section {
            ForEach(samplePrompts, id: \.0) { sample in
                Button(sample.0) {
                    drafts.instructions.instructions = sample.1
                }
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
