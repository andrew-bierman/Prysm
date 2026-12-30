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
    @State private var templateSelectionFeedback = 0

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
        .sensoryFeedback(.selection, trigger: selectedTab)
        .sensoryFeedback(.selection, trigger: templateSelectionFeedback)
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
                ForEach(InstructionTemplate.presets) { template in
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
        let trimmedCustom = customInstructions.trimmingCharacters(in: .whitespacesAndNewlines)
        let isSelected = useCustomInstructions && trimmedCustom == template.instructions
        return Button {
            if !isSelected {
                templateSelectionFeedback &+= 1
            }
            customInstructions = template.instructions
            useCustomInstructions = true
            handleInstructionsChange()
        } label: {
            InstructionTemplateRowContent(template: template, isSelected: isSelected)
                .equatable()
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct InstructionTemplateRowContent: View, Equatable {
    let template: InstructionTemplate
    let isSelected: Bool

    var body: some View {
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
}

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