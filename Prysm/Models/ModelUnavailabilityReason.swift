//
//  ModelUnavailabilityReason.swift
//  Prysm
//

import Foundation
import FoundationModels

/// Reason the on-device model is unavailable, including a fallback for reasons introduced in future OS versions.
/// Holds the only copy that explains it, so every screen says the same.
nonisolated enum ModelUnavailabilityReason: Equatable, Sendable {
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

    /// Maps an optional framework reason, preserving `nil`.
    static func from(_ reason: SystemLanguageModel.Availability.UnavailableReason?) -> ModelUnavailabilityReason? {
        reason.map(ModelUnavailabilityReason.init)
    }

    /// Fallback copy used when no specific reason is known.
    static let unavailableDescriptionText = "Apple Intelligence is not available on this device."

    /// For a request that failed because the model turned out to be missing.
    static let missingModelText = "The on-device model isn't ready yet. Make sure Apple Intelligence is enabled and finished downloading in Settings, then try again."

    /// Description text for an optional reason, including the nil fallback.
    static func descriptionText(for reason: ModelUnavailabilityReason?) -> String {
        reason?.descriptionText ?? unavailableDescriptionText
    }

    var descriptionText: String {
        switch self {
        case .deviceNotEligible:
            return "This device does not support Apple Intelligence. Prysm needs an iPhone 15 Pro or later, an iPad with A17 Pro or M1 or newer, an Apple Vision Pro, or a Mac with Apple silicon."
        case .appleIntelligenceNotEnabled:
            return "Apple Intelligence is turned off. Enable Apple Intelligence in Settings to use Prysm."
        case .modelNotReady:
            return "Apple Intelligence is still downloading. Wait for the download to finish, then try again."
        case .unknown:
            return "Apple Intelligence is currently unavailable. Please try again later."
        }
    }

    var showsOpenSettings: Bool {
        self == .appleIntelligenceNotEnabled
    }

    /// True when re-checking availability can resolve the issue without leaving the app.
    var showsRetryCheck: Bool {
        self == .modelNotReady || self == .unknown
    }

    /// Semantic SF Symbol matching the specific unavailability reason.
    var statusSymbol: String {
        switch self {
        case .deviceNotEligible:
            return "iphone.slash"
        case .appleIntelligenceNotEnabled:
            return "gear.badge.xmark"
        case .modelNotReady:
            return "arrow.down.circle"
        case .unknown:
            return "sparkles.slash"
        }
    }
}
