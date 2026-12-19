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

    private var activeGeneration: UInt64 = 0

    func generateRecipe(prompt: String) async {
        await generate(Recipe.self, prompt: prompt) { [weak self] in
            self?.generatedRecipe = $0
        }
    }

    func generateBookRecommendation(prompt: String) async {
        await generate(BookRecommendation.self, prompt: prompt) { [weak self] in
            self?.generatedBook = $0
        }
    }

    func generateTravelItinerary(prompt: String) async {
        await generate(TravelItinerary.self, prompt: prompt) { [weak self] in
            self?.generatedItinerary = $0
        }
    }

    func generateStory(prompt: String) async {
        await generate(StoryOutline.self, prompt: prompt) { [weak self] in
            self?.generatedStory = $0
        }
    }

    func generateBusinessIdea(prompt: String) async {
        await generate(BusinessIdea.self, prompt: prompt) { [weak self] in
            self?.generatedBusiness = $0
        }
    }

    func generateEmail(prompt: String) async {
        await generate(EmailDraft.self, prompt: prompt) { [weak self] in
            self?.generatedEmail = $0
        }
    }

    func generateProductReview(prompt: String) async {
        await generate(ProductReview.self, prompt: prompt) { [weak self] in
            self?.generatedReview = $0
        }
    }

    func generateQuickResponse(prompt: String) async -> String? {
        activeGeneration &+= 1
        let generation = activeGeneration
        clearResults()
        isLoading = true
        defer {
            if activeGeneration == generation {
                isLoading = false
            }
        }

        do {
            let session = LanguageModelSession()
            let response = try await session.respond(to: Prompt(prompt))
            guard activeGeneration == generation else { return nil }
            let text = response.content
            lastGeneratedContent = text
            return text
        } catch is CancellationError {
            return nil
        } catch {
            guard activeGeneration == generation else { return nil }
            errorMessage = handleFoundationModelsError(error)
            return nil
        }
    }

    func clearResults() {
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

    private func generate<T: Generable>(
        _ type: T.Type,
        prompt: String,
        assign: (T) -> Void
    ) async {
        activeGeneration &+= 1
        let generation = activeGeneration
        clearResults()
        isLoading = true
        defer {
            if activeGeneration == generation {
                isLoading = false
            }
        }

        do {
            let session = LanguageModelSession()
            let response = try await session.respond(
                to: Prompt(prompt),
                generating: type
            )
            guard activeGeneration == generation else { return }
            assign(response.content)
            lastGeneratedContent = response.content
        } catch is CancellationError {
            return
        } catch {
            guard activeGeneration == generation else { return }
            errorMessage = handleFoundationModelsError(error)
        }
    }

    private func handleFoundationModelsError(_ error: Error) -> String {
        if let generationError = error as? LanguageModelSession.GenerationError {
            return FoundationModelsErrorHandler.handleGenerationError(generationError)
        } else if let toolCallError = error as? LanguageModelSession.ToolCallError {
            return FoundationModelsErrorHandler.handleToolCallError(toolCallError)
        } else if let customError = error as? FoundationModelsError {
            return customError.localizedDescription
        } else {
            return error.localizedDescription
        }
    }
}