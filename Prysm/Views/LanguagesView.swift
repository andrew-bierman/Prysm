//
//  LanguagesView.swift
//  Prism
//
//  Based on Foundation-Models-Framework-Example
//

import SwiftUI
import FoundationModels

struct LanguagesView: View {
    let availability: () -> SystemLanguageModel.Availability
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("selectedLanguageModel") private var selectedModel = "default"
    @State private var state: ModelsTabState?

    init(availability: @escaping () -> SystemLanguageModel.Availability) {
        self.availability = availability
    }

    var body: some View {
        content
            .onAppear {
                refreshAvailability()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    refreshAvailability()
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch state {
        case .available:
            if availableModels.isEmpty {
                emptyStateView
            } else {
                modelsList
            }
        case .unavailable(let reason):
            ModelUnavailableContent(reason: reason)
        case nil:
            ProgressView {
                Text("Checking available models...")
                    .foregroundStyle(.secondaryText)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var availableModels: [LanguageModelInfo] {
        state?.models ?? []
    }

    private var emptyStateView: some View {
        ContentUnavailableView(
            "No models available",
            systemImage: "brain",
            description: Text("Language models will appear here when available")
                .foregroundStyle(.secondaryText)
        )
    }

    private var modelsList: some View {
        List {
            Section {
                ForEach(availableModels) { model in
                    ModelRow(
                        model: model,
                        isSelected: selectedModel == model.id,
                        action: {
                            selectedModel = model.id
                        }
                    )
                }
            } header: {
                Text(availableModels.count > 1 ? "Choose Your AI Model" : "Your AI Model")
                    .textCase(nil)
                    .foregroundStyle(.secondaryText)
            } footer: {
                Text(availableModels.count > 1 ? "Select the language model that best fits your needs" : "Prysm uses Apple's privacy-focused on-device language model")
                    .foregroundStyle(.secondaryText)
            }
        }
        .readableFormWidth()
    }

    private func refreshAvailability() {
        state = ModelsTabState(availability: availability())
    }
}

/// State of the Models tab derived from the framework's reported availability.
enum ModelsTabState: Equatable, Sendable {
    case available
    case unavailable(ModelUnavailabilityReason)

    init(availability: SystemLanguageModel.Availability) {
        switch availability {
        case .available:
            self = .available
        case .unavailable(let reason):
            self = .unavailable(ModelUnavailabilityReason(reason))
        }
    }

    var unavailableReason: ModelUnavailabilityReason? {
        guard case .unavailable(let reason) = self else { return nil }
        return reason
    }

    /// Models offered on this device. Empty when the system model is unavailable.
    var models: [LanguageModelInfo] {
        guard case .available = self else { return [] }

        var models = [
            LanguageModelInfo(
                id: "default",
                name: "On-Device Model",
                description: "Apple's privacy-focused language model",
                capabilities: ["Fast responses", "Privacy-focused", "Offline capable"],
                icon: "cpu",
                accentColor: .blue
            )
        ]

        // Only show pro model if pro features are enabled
        if AppConfig.showProFeatures {
            models.append(
                LanguageModelInfo(
                    id: "cloudPro",
                    name: "Cloud Pro Model",
                    description: "Advanced cloud-based model for complex tasks",
                    capabilities: ["Internet access", "Latest information", "Extended context"],
                    icon: "cloud.fill",
                    accentColor: .purple,
                    isPro: true
                )
            )
        }

        return models
    }
}

struct LanguageModelInfo: Identifiable {
    let id: String
    let name: String
    let description: String
    let capabilities: [String]
    let icon: String
    let accentColor: Color
    var isPro: Bool = false
}

struct ModelRow: View {
    let model: LanguageModelInfo
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.medium) {
                Label {
                    VStack(alignment: .leading, spacing: Spacing.xSmall) {
                        Text(model.isPro ? "\(model.name) (Pro)" : model.name)
                            .font(.headline)

                        Text(model.description)
                            .font(.subheadline)
                            .foregroundStyle(.secondaryText)

                        if !model.capabilities.isEmpty {
                            Text(model.capabilities.joined(separator: " · "))
                                .font(.caption)
                                .foregroundStyle(.secondaryText)
                        }
                    }
                } icon: {
                    Image(systemName: model.icon)
                        .foregroundStyle(model.accentColor)
                }

                Spacer(minLength: Spacing.small)

                if isSelected {
                    Image(systemName: "checkmark")
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview {
    NavigationStack {
        LanguagesView(availability: { .available })
    }
}
