//
//  AssistantView.swift
//  Prism
//
//  Configure assistant behavior and capabilities
//

import Foundation
import SwiftUI

struct AssistantView: View {
    @Environment(ChatViewModel.self) private var chatViewModel
    @Binding var selectedTab: Int
    @Binding var showingInstructionsSheet: Bool
    @Binding var selectedExample: ExampleType?
    let examplesViewModel: ContentViewModel
    @AppStorage("useCustomInstructions") private var useCustomInstructions = false
    @AppStorage("customInstructions") private var customInstructions = ""
    @State private var showInstructionsResetAlert = false
    @State private var observedInstructions: InstructionsSnapshot?

    var body: some View {
        Group {
            switch selectedTab {
            case 1:
                instructionsView
            default:
                ExamplesView(viewModel: examplesViewModel, selectedExample: $selectedExample)
            }
        }
        .navigationTitle("Assistant")
#if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
#endif
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Assistant Configuration", selection: $selectedTab) {
                    Text("Examples").tag(0)
                    Text("Instructions").tag(1)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            .horizontalBarOnly()
        }
        .sheet(isPresented: $showingInstructionsSheet) {
            InstructionsSheet(isPresented: $showingInstructionsSheet)
        }
        .onAppear {
            observedInstructions = currentInstructionsSnapshot
        }
        .onChange(of: useCustomInstructions) { _, _ in
            handleInstructionsChange()
        }
        .onChange(of: customInstructions) { _, _ in
            handleInstructionsChange()
        }
        .instructionChangeAlert(viewModel: chatViewModel, isPresented: $showInstructionsResetAlert)
    }

    private var currentInstructionsSnapshot: InstructionsSnapshot {
        InstructionsSnapshot(useCustom: useCustomInstructions, text: customInstructions)
    }

    private func handleInstructionsChange() {
        let snapshot = currentInstructionsSnapshot
        guard observedInstructions != snapshot else { return }
        observedInstructions = snapshot
        if InstructionChangePolicy.apply(to: chatViewModel) == .needsConfirmation {
            showInstructionsResetAlert = true
        }
    }

    private var instructionsView: some View {
        Form {
            Section {
                Toggle(isOn: $useCustomInstructions) {
                    Text("Enable Custom Instructions")
                    Text("Apply personalized instructions to all conversations")
                        .foregroundStyle(.secondaryText)
                }
            } header: {
                Text("Custom Instructions")
                    .textCase(nil)
                    .foregroundStyle(.secondaryText)
            }

            if useCustomInstructions {
                let trimmedCustom = customInstructions.trimmingCharacters(in: .whitespacesAndNewlines)
                Section {
                    if trimmedCustom.isEmpty {
                        Text("No instructions set. Tap Edit to add your preferences.")
                            .foregroundStyle(.secondaryText)
                    } else {
                        Text(customInstructions)
                    }

                    Button("Edit") {
                        showingInstructionsSheet = true
                    }
                } header: {
                    Text("Current Instructions")
                        .textCase(nil)
                        .foregroundStyle(.secondaryText)
                } footer: {
                    if !trimmedCustom.isEmpty {
                        Text("~\(estimateTokens(trimmedCustom)) tokens included with each message")
                            .monospacedDigit()
                            .foregroundStyle(.secondaryText)
                    }
                }
            }

            Section {
                ForEach(instructionTemplates, id: \.name) { template in
                    templateRow(template)
                }
            } header: {
                Text("Quick Templates")
                    .textCase(nil)
                    .foregroundStyle(.secondaryText)
            }
        }
        .formStyle(.grouped)
        .readableFormWidth()
    }

    private func templateRow(_ template: InstructionTemplate) -> some View {
        let isSelected = useCustomInstructions && customInstructions == template.instructions
        return Button {
            customInstructions = template.instructions
            useCustomInstructions = true
            handleInstructionsChange()
        } label: {
            HStack(spacing: Spacing.medium) {
                Label {
                    VStack(alignment: .leading, spacing: Spacing.xSmall) {
                        Text(template.name)
                        Text(template.description)
                            .font(.caption)
                            .foregroundStyle(.secondaryText)
                    }
                } icon: {
                    Image(systemName: template.icon)
                        .foregroundStyle(.tint)
                }

                Spacer(minLength: Spacing.small)

                if isSelected {
                    Image(systemName: "checkmark")
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct InstructionTemplate {
    let name: String
    let icon: String
    let description: String
    let instructions: String
}

let instructionTemplates = [
    InstructionTemplate(
        name: "Professional",
        icon: "briefcase.fill",
        description: "Formal and detailed",
        instructions: "Please provide professional, well-structured responses with clear explanations. Use formal language and be thorough in your answers."
    ),
    InstructionTemplate(
        name: "Concise",
        icon: "text.line.first.and.arrowtriangle.forward",
        description: "Brief and to the point",
        instructions: "Keep responses brief and to the point. Avoid unnecessary elaboration. Focus on key information only."
    ),
    InstructionTemplate(
        name: "Creative",
        icon: "paintbrush.fill",
        description: "Imaginative and engaging",
        instructions: "Be creative and imaginative in your responses. Use metaphors, analogies, and engaging language to make explanations more interesting."
    ),
    InstructionTemplate(
        name: "Teacher",
        icon: "graduationcap.fill",
        description: "Educational approach",
        instructions: "Explain concepts as if teaching. Break down complex ideas into simple parts. Provide examples and ensure understanding."
    ),
    InstructionTemplate(
        name: "Technical",
        icon: "chevron.left.forwardslash.chevron.right",
        description: "Detailed technical focus",
        instructions: "Provide detailed technical explanations with precision. Include code examples where relevant. Focus on accuracy and completeness."
    ),
    InstructionTemplate(
        name: "Friendly",
        icon: "face.smiling.fill",
        description: "Warm and conversational",
        instructions: "Be warm, friendly, and conversational. Use a casual tone while remaining helpful and informative."
    )
]

#Preview {
    NavigationStack {
        AssistantView(
            selectedTab: .constant(0),
            showingInstructionsSheet: .constant(false),
            selectedExample: .constant(nil),
            examplesViewModel: ContentViewModel()
        )
    }
    .environment(ChatViewModel())
    .environment(SheetDrafts())
}