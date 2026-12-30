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
    var onContinue: (() -> Void)? = nil
    var onRefresh: (() -> Void)? = nil
    @State private var refreshFeedback = 0

    var body: some View {
        ContentUnavailableView {
            Label("Apple Intelligence Not Available", systemImage: reason?.statusSymbol ?? "sparkles.slash")
        } description: {
            Text(ModelUnavailabilityReason.descriptionText(for: reason))
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondaryText)
        } actions: {
            if reason?.showsOpenSettings == true {
                Button("Open Settings") {
                    openModelSettings()
                }
                .buttonStyle(.borderedProminent)
                .modifier(ProminentButtonTint())
            }

            if let onRefresh, reason?.showsRetryCheck == true {
                Button("Check Again", systemImage: "arrow.clockwise") {
                    refreshFeedback &+= 1
                    onRefresh()
                }
                .buttonStyle(.bordered)
            }

            if let onContinue {
                Button("Continue Anyway", action: onContinue)
                    .buttonStyle(.bordered)
                    // The accent color is hard to read on its own light fill
                    .tint(.primary)
            }
        }
        .sensoryFeedback(.selection, trigger: refreshFeedback)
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

    var body: some View {
        ModelUnavailableContent(
            reason: ModelUnavailabilityReason.from(reason),
            onContinue: { dismiss() }
        )
#if os(macOS)
        .padding()
        .frame(minWidth: 500, minHeight: 300)
#endif
    }
}

#Preview {
    ModelUnavailableView(reason: .deviceNotEligible)
}
