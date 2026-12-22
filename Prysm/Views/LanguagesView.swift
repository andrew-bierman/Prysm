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
    @State private var availableModels: [LanguageModelInfo] = []

    init(availability: @escaping () -> SystemLanguageModel.Availability = { SystemLanguageModel.default.availability }) {
        self.availability = availability
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.large) {
                headerView

                if let state {
                    switch state {
                    case .available:
                        if availableModels.isEmpty {
                            emptyStateView
                        } else {
                            modelsList
                        }
                    case .unavailable(let reason):
                        unavailableView(for: reason)
                    }
                } else {
                    ProgressView("Checking available models...")
                        .frame(maxWidth: .infinity)
                        .padding()
                }
            }
            .padding()
        }
        .task {
            refreshAvailability()
        }
        .onAppear {
            refreshAvailability()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                refreshAvailability()
            }
        }
    }

    private var headerView: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            Text(availableModels.count > 1 ? "Choose Your AI Model" : "Your AI Model")
                .font(.title2)
                .bold()

            Text(availableModels.count > 1 ? "Select the language model that best fits your needs" : "Prysm uses Apple's privacy-focused on-device language model")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private func unavailableView(for reason: ModelUnavailabilityReason) -> some View {
        ContentUnavailableView {
            Label("Apple Intelligence Not Available", systemImage: "sparkles.slash")
        } description: {
            Text(reason.descriptionText)
                .multilineTextAlignment(.center)
        } actions: {
            if reason.showsOpenSettings {
                Button("Open Settings") {
                    openSettings()
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }

    private func openSettings() {
#if os(iOS) || os(visionOS)
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
#else
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.siri") {
            NSWorkspace.shared.open(url)
        }
#endif
    }

    private var emptyStateView: some View {
        VStack(spacing: Spacing.medium) {
            Image(systemName: "brain")
                .font(.system(size: 60))
                .foregroundStyle(.secondary)

            Text("No models available")
                .font(.headline)

            Text("Language models will appear here when available")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.xLarge * 2)
    }

    private var modelsList: some View {
        VStack(spacing: Spacing.medium) {
            ForEach(availableModels) { model in
                ModelCard(
                    model: model,
                    isSelected: selectedModel == model.id,
                    action: {
                        selectedModel = model.id
                    }
                )
            }
        }
    }

    private func refreshAvailability() {
        let newState = ModelsTabState(availability: availability())
        state = newState
        availableModels = newState.models
    }
}

/// Reason the on-device model is unavailable, including a fallback for reasons introduced in future OS versions.
enum ModelUnavailabilityReason: Equatable, Sendable {
    case deviceNotEligible
    case appleIntelligenceNotEnabled
    case modelNotReady
    case unknown

    init(_ reason: SystemLanguageModel.Availability.UnavailableReason) {
        switch reason {
        case .deviceNotEligible:
            self = .deviceNotEligible
        case .appleIntelligenceNotEnabled:
            self = .appleIntelligenceNotEnabled
        case .modelNotReady:
            self = .modelNotReady
        @unknown default:
            self = .unknown
        }
    }

    /// Matches the guidance shown by `ModelUnavailableView`.
    var descriptionText: String {
        switch self {
        case .deviceNotEligible:
            return "This device is not eligible for Apple Intelligence. Foundation Models Framework requires an iPhone 15 Pro or later, iPad with A17 Pro or M1 and newer, Apple Vision Pro, or a Mac with Apple silicon."
        case .appleIntelligenceNotEnabled:
            return "Apple Intelligence is not enabled. Please enable Apple Intelligence in Settings to use Foundation Models Framework."
        case .modelNotReady:
            return "Apple Intelligence models are still downloading. Please wait for the download to complete and try again."
        case .unknown:
            return "Apple Intelligence is currently unavailable. Please try again later."
        }
    }

    var showsOpenSettings: Bool {
        self == .appleIntelligenceNotEnabled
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

struct ModelCard: View {
    let model: LanguageModelInfo
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                HStack {
                    Image(systemName: model.icon)
                        .font(.largeTitle)
                        .foregroundStyle(model.accentColor)

                    Spacer()

                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.title2)
                            .foregroundStyle(.green)
                    }

                    if model.isPro {
                        Label("Pro", systemImage: "star.fill")
                            .font(.caption)
                            .padding(.horizontal, Spacing.small)
                            .padding(.vertical, Spacing.xSmall)
                            .background(model.accentColor.opacity(0.2))
                            .clipShape(Capsule())
                    }
                }

                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    Text(model.name)
                        .font(.headline)

                    Text(model.description)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                if !model.capabilities.isEmpty {
                    HStack(spacing: Spacing.small) {
                        ForEach(model.capabilities.prefix(3), id: \.self) { capability in
                            Text(capability)
                                .font(.caption)
                                .padding(.horizontal, Spacing.small)
                                .padding(.vertical, Spacing.xSmall)
                                .background(.secondary.opacity(0.1))
                                .clipShape(Capsule())
                        }
                    }
                }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isSelected ? model.accentColor.opacity(0.1) : Color.clear)
            .overlay(
                RoundedRectangle(cornerRadius: CornerRadius.large)
                    .stroke(isSelected ? model.accentColor : Color.secondary.opacity(0.2), lineWidth: isSelected ? 2 : 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: CornerRadius.large))
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    NavigationStack {
        LanguagesView()
    }
}