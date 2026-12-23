//
//  ModelUnavailableView.swift
//  Prism
//
//  Based on Foundation-Models-Framework-Example
//

import SwiftUI
import FoundationModels

/// Shared unavailability UI used by both the Models tab and the modal sheet.
struct ModelUnavailableContent: View {
    let reason: ModelUnavailabilityReason?
    var onContinue: (() -> Void)?

    var body: some View {
        ContentUnavailableView {
            Label("Apple Intelligence Not Available", systemImage: "sparkles.slash")
        } description: {
            Text(ModelUnavailabilityReason.descriptionText(for: reason))
                .multilineTextAlignment(.center)
        } actions: {
            if reason?.showsOpenSettings == true {
                Button("Open Settings") {
                    openModelSettings()
                }
                .buttonStyle(.borderedProminent)
            }

            if let onContinue {
                Button("Continue Anyway", action: onContinue)
                    .buttonStyle(.bordered)
            }
        }
    }
}

private func openModelSettings() {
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

struct ModelUnavailableView: View {
    let reason: SystemLanguageModel.Availability.UnavailableReason?
    @Environment(\.dismiss) private var dismiss

    private var systemBackgroundColor: Color {
#if os(iOS) || os(visionOS)
        Color(UIColor.systemBackground)
#else
        Color(NSColor.windowBackgroundColor)
#endif
    }

    var body: some View {
        ModelUnavailableContent(
            reason: ModelUnavailabilityReason.from(reason),
            onContinue: { dismiss() }
        )
#if os(iOS) || os(visionOS)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(systemBackgroundColor)
#else
        .frame(width: 500, height: 300)
        .background(systemBackgroundColor)
#endif
    }
}

#Preview {
    ModelUnavailableView(reason: .deviceNotEligible)
}