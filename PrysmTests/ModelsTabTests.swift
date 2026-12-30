//
//  ModelsTabTests.swift
//  PrysmTests
//
//  Tests for Models tab availability state derived from FoundationModels.
//

import Foundation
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
        #expect(state.models.first?.capabilitiesSummary == "Fast responses · Privacy-focused · Offline capable")
        #expect(state.models == ModelsTabState(availability: .available).models)
    }

    @Test("deviceNotEligible shows unavailable guidance and no models")
    func testDeviceNotEligible() {
        let state = ModelsTabState(availability: .unavailable(.deviceNotEligible))

        #expect(state == .unavailable(.deviceNotEligible))
        #expect(state.models.isEmpty)
        #expect(state.unavailableReason == .deviceNotEligible)
        #expect(
            state.unavailableReason?.descriptionText
                == "This device does not support Apple Intelligence. Prysm needs an iPhone 15 Pro or later, an iPad with A17 Pro or M1 or newer, an Apple Vision Pro, or a Mac with Apple silicon."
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
                == "Apple Intelligence is turned off. Enable Apple Intelligence in Settings to use Prysm."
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
                == "Apple Intelligence is still downloading. Wait for the download to finish, then try again."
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

#if DEBUG
    @Test("The sheet, chat alert, Model tab and examples explain a reason in the same words")
    func testSameExplanationEverywhere() async {
        let reasons: [SystemLanguageModel.Availability.UnavailableReason] = [
            .deviceNotEligible, .appleIntelligenceNotEnabled, .modelNotReady
        ]
        for reason in reasons {
            let service = ScriptedModelService(availability: .unavailable(reason))
            let sheet = ModelUnavailabilityReason.descriptionText(for: ModelUnavailabilityReason.from(reason))
            let modelTab = ModelsTabState(availability: service.availability).unavailableReason?.descriptionText
            let chat = ChatViewModel(service: service)
            #expect(!(await chat.sendMessage("Hello")))
            let example = ContentViewModel(service: service)
            await example.generateRecipe(prompt: "Pasta")

            #expect(modelTab == sheet)
            #expect(chat.errorMessage == sheet)
            #expect(example.errorMessage == sheet)
            #expect(!sheet.contains("Foundation Models"))
        }
    }
#endif
}
