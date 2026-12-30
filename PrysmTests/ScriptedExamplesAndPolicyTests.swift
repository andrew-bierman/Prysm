//
//  ScriptedExamplesAndPolicyTests.swift
//  PrysmTests
//

import Foundation
import FoundationModels
import Testing
@testable import Prysm

private nonisolated func assertPolicySendable<T: Sendable>(_: T.Type) {}

@MainActor
struct ScriptedExamplesAndPolicyTests {

    @Test("ScriptedModelService supports end-to-end generation for all structured Example capabilities")
    func testScriptedServiceAllExampleTypes() async {
        let service = ScriptedModelService(availability: .available)
        let viewModel = ContentViewModel(service: service)

        await viewModel.generateRecipe(prompt: "Pasta")
        #expect(viewModel.generatedRecipe?.name == "Scripted Pasta")
        #expect(viewModel.formattedResultMarkdown?.contains("# Scripted Pasta") == true)

        await viewModel.generateBookRecommendation(prompt: "Dune")
        #expect(viewModel.generatedBook?.title == "Scripted Dune")
        #expect(viewModel.generatedRecipe == nil)
        #expect(viewModel.formattedResultMarkdown?.contains("# Scripted Dune") == true)

        await viewModel.generateTravelItinerary(prompt: "Kyoto")
        #expect(viewModel.generatedItinerary?.destination == "Kyoto")
        #expect(viewModel.generatedItinerary?.activities.count == 1)
        #expect(viewModel.formattedResultMarkdown?.contains("# Kyoto") == true)

        await viewModel.generateStory(prompt: "Lighthouse")
        #expect(viewModel.generatedStory?.title == "Scripted Lighthouse")
        #expect(viewModel.formattedResultMarkdown?.contains("## Themes") == true)

        await viewModel.generateBusinessIdea(prompt: "Notes")
        #expect(viewModel.generatedBusiness?.name == "Scripted Notes")
        #expect(viewModel.formattedResultMarkdown?.contains("## Timeline") == true)

        await viewModel.generateEmail(prompt: "Interview")
        #expect(viewModel.generatedEmail?.subject == "Re: Interview")
        #expect(viewModel.formattedResultMarkdown?.contains("Subject: Re: Interview") == true)

        await viewModel.generateProductReview(prompt: "Headphones")
        #expect(viewModel.generatedReview?.productName == "Headphones")
        #expect(viewModel.formattedResultMarkdown?.contains("Verdict: Would Recommend") == true)
    }

    @Test("Instruction change policy value types conform to Sendable off the main actor")
    nonisolated func testInstructionPolicySendable() {
        assertPolicySendable(InstructionsSnapshot.self)
        assertPolicySendable(InstructionChangeOutcome.self)
        assertPolicySendable(InstructionChangeDecision.self)

        let snapshot = InstructionsSnapshot(useBase: true, useCustom: false, text: "")
        #expect(snapshot == InstructionsSnapshot(useBase: true, useCustom: false, text: ""))
        #expect(InstructionChangeDecision.keepCurrentChat != InstructionChangeDecision.startNewChat)
    }

    @Test("SettingsReset generation defaults stay synced with GenerationLimits constants")
    func testSettingsResetMatchesGenerationLimits() {
        #expect(SettingsReset.generationOptionDefaults["temperature"] as? Double == GenerationLimits.defaultTemperature)
        #expect(SettingsReset.generationOptionDefaults["maxTokens"] as? Int == GenerationLimits.defaultResponseLength)
        #expect(SettingsReset.generationOptionDefaults["streamResponses"] as? Bool == GenerationLimits.defaultStreamResponses)
        #expect(SettingsReset.generationOptionDefaults["autoSummarize"] as? Bool == GenerationLimits.defaultAutoSummarize)
        #expect(SettingsReset.generationOptionDefaults["contextWindowSize"] as? Int == GenerationLimits.defaultContextWindow)
    }
}
