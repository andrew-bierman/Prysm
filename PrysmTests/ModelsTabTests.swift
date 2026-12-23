//
//  ModelsTabTests.swift
//  PrysmTests
//
//  Tests for Models tab availability state derived from FoundationModels.
//

import Testing
import FoundationModels
@testable import Prysm

@MainActor
struct ModelsTabTests {

    @Test("available shows the on-device model and no unavailable guidance")
    func testAvailableState() {
        let state = ModelsTabState(availability: .available)

        #expect(state == .available)
        #expect(state.unavailableReason == nil)
        #expect(state.models.map(\.id) == ["default"])
        #expect(state.models.first?.name == "On-Device Model")
    }

    @Test("deviceNotEligible shows unavailable guidance and no models")
    func testDeviceNotEligible() {
        let state = ModelsTabState(availability: .unavailable(.deviceNotEligible))

        #expect(state == .unavailable(.deviceNotEligible))
        #expect(state.models.isEmpty)
        #expect(state.unavailableReason == .deviceNotEligible)
        #expect(
            state.unavailableReason?.descriptionText
                == "This device is not eligible for Apple Intelligence. Foundation Models Framework requires an iPhone 15 Pro or later, iPad with A17 Pro or M1 and newer, Apple Vision Pro, or a Mac with Apple silicon."
        )
        #expect(state.unavailableReason?.showsOpenSettings == false)
    }

    @Test("appleIntelligenceNotEnabled shows guidance, settings action and no models")
    func testAppleIntelligenceNotEnabled() {
        let state = ModelsTabState(availability: .unavailable(.appleIntelligenceNotEnabled))

        #expect(state == .unavailable(.appleIntelligenceNotEnabled))
        #expect(state.models.isEmpty)
        #expect(
            state.unavailableReason?.descriptionText
                == "Apple Intelligence is not enabled. Please enable Apple Intelligence in Settings to use Foundation Models Framework."
        )
        #expect(state.unavailableReason?.showsOpenSettings == true)
    }

    @Test("modelNotReady shows download guidance and no models")
    func testModelNotReady() {
        let state = ModelsTabState(availability: .unavailable(.modelNotReady))

        #expect(state == .unavailable(.modelNotReady))
        #expect(state.models.isEmpty)
        #expect(
            state.unavailableReason?.descriptionText
                == "Apple Intelligence models are still downloading. Please wait for the download to complete and try again."
        )
        #expect(state.unavailableReason?.showsOpenSettings == false)
    }

    @Test("unknown unavailable reason uses generic fallback guidance")
    func testUnknownReason() {
        let unknown = ModelUnavailabilityReason.unknown
        #expect(unknown.descriptionText == "Apple Intelligence is currently unavailable. Please try again later.")
        #expect(unknown.showsOpenSettings == false)
    }

    @Test("optional reason mapping preserves nil and matches framework reasons")
    func testOptionalReasonMapping() {
        #expect(ModelUnavailabilityReason.from(nil) == nil)
        #expect(ModelUnavailabilityReason.from(.deviceNotEligible) == .deviceNotEligible)
        #expect(
            ModelUnavailabilityReason.from(.appleIntelligenceNotEnabled)
                == .appleIntelligenceNotEnabled
        )
        #expect(ModelUnavailabilityReason.from(.modelNotReady) == .modelNotReady)
    }

    @Test("nil reason uses fallback copy and known reasons reuse their guidance")
    func testOptionalReasonDescriptionText() {
        #expect(
            ModelUnavailabilityReason.descriptionText(for: nil)
                == "Apple Intelligence is not available on this device."
        )
        #expect(
            ModelUnavailabilityReason.descriptionText(for: .unknown)
                == "Apple Intelligence is currently unavailable. Please try again later."
        )
    }

    @Test("injected availability closure drives view state without touching the real model")
    func testInjectedAvailability() {
        let unavailable = LanguagesView(availability: { .unavailable(.deviceNotEligible) })
        let available = LanguagesView(availability: { .available })

        #expect(unavailable.availability() == .unavailable(.deviceNotEligible))
        #expect(available.availability() == .available)
    }
}
