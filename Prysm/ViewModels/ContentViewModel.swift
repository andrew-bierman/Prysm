//
//  ContentViewModel.swift
//  Prism
//
//  Based on Foundation-Models-Framework-Example
//

import Foundation
import FoundationModels
import Observation

@MainActor
@Observable
final class ContentViewModel {
    var isLoading = false
    var errorMessage: String?
    var lastGeneratedContent: Any?

    // For displaying results
    var generatedRecipe: Recipe?
    var generatedBook: BookRecommendation?
    var generatedItinerary: TravelItinerary?
    var generatedStory: StoryOutline?
    var generatedBusiness: BusinessIdea?
    var generatedEmail: EmailDraft?
    var generatedReview: ProductReview?

    private var resultRevision = UUID()

    private let service: any ModelService

    init(service: any ModelService = LiveModelService()) {
        self.service = service
    }

    /// Serializes requests and checks availability each time, including after Settings changes.
    /// The operation seam lets lifecycle tests run without invoking the on-device model.
    func generate<Value>(
        prompt: String,
        publish: @MainActor (Value) -> Void = { _ in },
        operation: @MainActor () async throws -> Value
    ) async -> Value? {
        guard !isLoading, !Task.isCancelled,
              !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        clearResults()
        let revision = resultRevision

        switch service.availability {
        case .available:
            break
        case .unavailable(let reason):
            switch reason {
            case .deviceNotEligible:
                errorMessage = "Apple Intelligence is not supported on this device."
            case .appleIntelligenceNotEnabled:
                errorMessage = "Enable Apple Intelligence in Settings to generate content."
            case .modelNotReady:
                errorMessage = "Apple Intelligence is still downloading. Try again when it is ready."
            @unknown default:
                errorMessage = "Apple Intelligence is currently unavailable. Please try again later."
            }
            return nil
        }

        isLoading = true
        defer { isLoading = false }
        do {
            let value = try await operation()
            // A provider may complete even after its caller has cancelled.
            try Task.checkCancellation()
            guard revision == resultRevision else { return nil }
            // Publish before releasing the loading guard, without another suspension.
            publish(value)
            return value
        } catch is CancellationError {
            return nil
        } catch {
            if !Task.isCancelled, revision == resultRevision {
                errorMessage = handleFoundationModelsError(error)
            }
            return nil
        }
    }

    func generateRecipe(prompt: String) async {
        _ = await generate(prompt: prompt, publish: { content in
            self.generatedRecipe = content
            self.lastGeneratedContent = content
        }, operation: {
            try await self.service.generate(Recipe.self, from: prompt, instructions: nil)
        })
    }

    func generateBookRecommendation(prompt: String) async {
        _ = await generate(prompt: prompt, publish: { content in
            self.generatedBook = content
            self.lastGeneratedContent = content
        }, operation: {
            try await self.service.generate(BookRecommendation.self, from: prompt, instructions: nil)
        })
    }

    func generateTravelItinerary(prompt: String) async {
        _ = await generate(prompt: prompt, publish: { content in
            self.generatedItinerary = content
            self.lastGeneratedContent = content
        }, operation: {
            try await self.service.generate(TravelItinerary.self, from: prompt, instructions: nil)
        })
    }

    func generateStory(prompt: String) async {
        _ = await generate(prompt: prompt, publish: { content in
            self.generatedStory = content
            self.lastGeneratedContent = content
        }, operation: {
            try await self.service.generate(StoryOutline.self, from: prompt, instructions: nil)
        })
    }

    func generateBusinessIdea(prompt: String) async {
        _ = await generate(prompt: prompt, publish: { content in
            self.generatedBusiness = content
            self.lastGeneratedContent = content
        }, operation: {
            try await self.service.generate(BusinessIdea.self, from: prompt, instructions: nil)
        })
    }

    func generateEmail(prompt: String) async {
        _ = await generate(prompt: prompt, publish: { content in
            self.generatedEmail = content
            self.lastGeneratedContent = content
        }, operation: {
            try await self.service.generate(EmailDraft.self, from: prompt, instructions: nil)
        })
    }

    func generateProductReview(prompt: String) async {
        _ = await generate(prompt: prompt, publish: { content in
            self.generatedReview = content
            self.lastGeneratedContent = content
        }, operation: {
            try await self.service.generate(ProductReview.self, from: prompt, instructions: nil)
        })
    }

    func generateQuickResponse(prompt: String) async -> String? {
        return await generate(prompt: prompt, publish: { text in
            self.lastGeneratedContent = text
        }, operation: {
            try await self.service.makeSession(instructions: "").respond(to: prompt, options: GenerationOptions())
        })
    }

    func clearResults() {
        resultRevision = UUID()
        generatedRecipe = nil
        generatedBook = nil
        generatedItinerary = nil
        generatedStory = nil
        generatedBusiness = nil
        generatedEmail = nil
        generatedReview = nil
        lastGeneratedContent = nil
        errorMessage = nil
    }

    private func handleFoundationModelsError(_ error: Error) -> String {
        FoundationModelsErrorHandler.userMessage(for: error)
    }
}
