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
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let limits: GenerationLimits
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

    /// At accessibility sizes the words would squeeze the slider and break
    /// apart. The value and the footer say the same.
    private var showsSliderEnds: Bool { !dynamicTypeSize.isAccessibilitySize }

    private var temperatureSection: some View {
        let clampedTemperature = limits.temperature(temperature)
        return Section {
            LabeledContent("Temperature") {
                Text(GenerationOptionsFormatting.temperatureDisplayValue(clampedTemperature))
                    .monospacedDigit()
                    .foregroundStyle(.secondaryText)
            }

            Slider(value: Binding(
                get: { clampedTemperature },
                set: { temperature = $0 }
            ), in: limits.temperatures, step: 0.1) {
                Text("Creativity")
            } minimumValueLabel: {
                if showsSliderEnds { Text("Conservative").font(.caption) }
            } maximumValueLabel: {
                if showsSliderEnds { Text("Creative").font(.caption) }
            }
            .labelsHidden()
            .accessibilityLabel("Creativity")
            .accessibilityValue(GenerationOptionsFormatting.temperatureAccessibilityValue(clampedTemperature))

            PrysmGlassContainer(spacing: Spacing.small) {
                HStack(spacing: Spacing.small) {
                    let activeBand = GenerationOptionsFormatting.creativityLabel(for: clampedTemperature)
                    ForEach(GenerationOptionsFormatting.creativityPresets) { preset in
                        let isSelected = activeBand == preset.label
                        let targetTemperature = limits.temperature(preset.temperature)
                        Button {
                            temperature = targetTemperature
                        } label: {
                            Text(preset.label)
                                .font(.caption.weight(isSelected ? .semibold : .regular))
                                .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, Spacing.small)
                                .contentShape(Capsule())
                                .prysmGlassSurface(
                                    cornerRadius: CornerRadius.pill,
                                    interactive: true,
                                    tint: isSelected ? .accentColor : nil
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                        .accessibilityHint("Sets temperature to \(targetTemperature.formatted(.number.precision(.fractionLength(1))))")
                    }
                }
                .padding(.vertical, 2)
            }
        } header: {
            Text("Creativity")
                .textCase(nil)
                .foregroundStyle(.secondaryText)
        } footer: {
            Text("Higher values make responses more creative and varied")
                .foregroundStyle(.secondaryText)
        }
    }

    private var tokensSection: some View {
        let clampedTokens = limits.responseLength(maxTokens)
        return Section {
            LabeledContent("Maximum Tokens") {
                Text("\(clampedTokens)")
                    .monospacedDigit()
                    .foregroundStyle(.secondaryText)
            }

            Slider(value: Binding(
                get: { Double(clampedTokens) },
                set: { maxTokens = Int($0) }
            ), in: Double(limits.responseLengths.lowerBound)...Double(limits.responseLengths.upperBound), step: 256) {
                Text("Response Length")
            } minimumValueLabel: {
                if showsSliderEnds { Text("Short").font(.caption) }
            } maximumValueLabel: {
                if showsSliderEnds { Text("Long").font(.caption) }
            }
            .labelsHidden()
            .accessibilityLabel("Response Length")
            .accessibilityValue("\(clampedTokens) tokens")
        } header: {
            Text("Response Length")
                .textCase(nil)
                .foregroundStyle(.secondaryText)
        } footer: {
            Text("Maximum tokens per response")
                .foregroundStyle(.secondaryText)
        }
    }

    private var behaviorSection: some View {
        Section {
            Toggle(isOn: $streamResponses) {
                Text("Stream Responses")
                Text("Show responses as they're generated")
                    .foregroundStyle(.secondaryText)
            }

            Toggle(isOn: $autoSummarize) {
                Text("Auto-Summarize")
                Text("Automatically summarize long conversations")
                    .foregroundStyle(.secondaryText)
            }

            Stepper(value: Binding(
                get: { limits.contextWindow(contextWindowSize) },
                set: { contextWindowSize = $0 }
            ), in: limits.contextWindows, step: 1024) {
                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    Text("Context Window")
                    Text("\(limits.contextWindow(contextWindowSize)) tokens")
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                }
            }
        } header: {
            Text("Behavior")
                .textCase(nil)
                .foregroundStyle(.secondaryText)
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
        SettingsReset.resetGenerationOptions()
    }
}

enum GenerationOptionsFormatting {
    nonisolated struct CreativityPreset: Identifiable, Equatable, Sendable {
        let label: String
        let temperature: Double
        var id: String { label }
    }

    static let creativityPresets: [CreativityPreset] = [
        CreativityPreset(label: "Focused", temperature: 0.2),
        CreativityPreset(label: "Balanced", temperature: 0.7),
        CreativityPreset(label: "Creative", temperature: 1.0)
    ]

    static func creativityLabel(for temperature: Double) -> String {
        if temperature <= 0.35 { return "Focused" }
        if temperature <= 0.85 { return "Balanced" }
        return "Creative"
    }

    static func temperatureDisplayValue(_ temperature: Double) -> String {
        let formatted = temperature.formatted(.number.precision(.fractionLength(1)))
        return "\(creativityLabel(for: temperature)) · \(formatted)"
    }

    static func temperatureAccessibilityValue(_ temperature: Double) -> String {
        let formatted = temperature.formatted(.number.precision(.fractionLength(1)))
        return "\(formatted), \(creativityLabel(for: temperature))"
    }

    static func summary(temperature: Double, maxTokens: Int, limits: GenerationLimits) -> String {
        let clampedTemperature = limits.temperature(temperature)
        let clampedTokens = limits.responseLength(maxTokens)
        return "\(creativityLabel(for: clampedTemperature)) · \(clampedTokens) max"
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
        GenerationOptionsView(limits: GenerationLimits(contextSize: 4096))
    }
}
