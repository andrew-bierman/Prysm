//
//  GenerationOptionsView.swift
//  Prism
//
//  Based on Foundation-Models-Framework-Example
//

import SwiftUI
import FoundationModels

struct GenerationOptionsView: View {
    @AppStorage("temperature") private var temperature: Double = 0.7
    @AppStorage("maxTokens") private var maxTokens: Int = 2048
    @AppStorage("streamResponses") private var streamResponses: Bool = true
    @AppStorage("autoSummarize") private var autoSummarize: Bool = true
    @AppStorage("contextWindowSize") private var contextWindowSize: Int = 4096

    @State private var showingResetConfirmation = false
    var showsNavigationTitle = true

    var body: some View {
        Form {
            temperatureSection
            tokensSection
            behaviorSection
            resetSection
        }
        .formStyle(.grouped)
        .readableFormWidth()
        .optionalNavigationTitle("Generation Options", isEnabled: showsNavigationTitle)
    }

    private var temperatureSection: some View {
        Section {
            LabeledContent("Temperature") {
                Text(temperature, format: .number.precision(.fractionLength(1)))
                    .monospacedDigit()
            }

            Slider(value: $temperature, in: 0...2, step: 0.1) {
                Text("Creativity")
            } minimumValueLabel: {
                Text("Conservative").font(.caption)
            } maximumValueLabel: {
                Text("Creative").font(.caption)
            }
            .labelsHidden()
            .accessibilityLabel("Creativity")
        } header: {
            Text("Creativity")
                .textCase(nil)
        } footer: {
            Text("Higher values make responses more creative and varied")
        }
    }

    private var tokensSection: some View {
        Section {
            LabeledContent("Maximum Tokens") {
                Text("\(maxTokens)")
                    .monospacedDigit()
            }

            Slider(value: Binding(
                get: { Double(maxTokens) },
                set: { maxTokens = Int($0) }
            ), in: 256...8192, step: 256) {
                Text("Response Length")
            } minimumValueLabel: {
                Text("Short").font(.caption)
            } maximumValueLabel: {
                Text("Long").font(.caption)
            }
            .labelsHidden()
            .accessibilityLabel("Response Length")
        } header: {
            Text("Response Length")
                .textCase(nil)
        } footer: {
            Text("Maximum tokens per response")
        }
    }

    private var behaviorSection: some View {
        Section {
            Toggle(isOn: $streamResponses) {
                Text("Stream Responses")
                Text("Show responses as they're generated")
            }

            Toggle(isOn: $autoSummarize) {
                Text("Auto-Summarize")
                Text("Automatically summarize long conversations")
            }

            Stepper(value: $contextWindowSize, in: 1024...16384, step: 1024) {
                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    Text("Context Window")
                    Text("\(contextWindowSize) tokens")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Behavior")
                .textCase(nil)
        }
    }

    private var resetSection: some View {
        Section {
            Button {
                showingResetConfirmation = true
            } label: {
                Label("Reset to Defaults", systemImage: "arrow.counterclockwise")
            }
            // Attached to the row so iPad anchors the dialog to it.
            .confirmationDialog("Reset to Defaults?", isPresented: $showingResetConfirmation) {
                Button("Reset", role: .destructive) {
                    resetToDefaults()
                }
            } message: {
                Text("This will reset all generation options to their default values.")
            }
        }
    }

    private func resetToDefaults() {
        temperature = 0.7
        maxTokens = 2048
        streamResponses = true
        autoSummarize = true
        contextWindowSize = 4096
        // Clean up legacy topP key
        UserDefaults.standard.removeObject(forKey: "topP")
    }
}

private extension View {
    @ViewBuilder
    func optionalNavigationTitle(_ title: String, isEnabled: Bool) -> some View {
        if isEnabled {
            self
                .navigationTitle(title)
#if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
#endif
        } else {
            self
        }
    }
}

#Preview {
    NavigationStack {
        GenerationOptionsView()
    }
}
