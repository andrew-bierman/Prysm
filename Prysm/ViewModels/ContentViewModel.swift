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

    @ObservationIgnored private var resultRevision = UUID()
    @ObservationIgnored private let service: any ModelService
    @ObservationIgnored private let defaults: UserDefaults

    init(service: any ModelService = LiveModelService(), defaults: UserDefaults = .standard) {
        self.service = service
        self.defaults = defaults
    }

    /// Clamped generation parameters honoring the user's saved creativity and response length.
    var generationParameters: (temperature: Double, maximumResponseTokens: Int) {
        let limits = GenerationLimits(contextSize: service.contextSize)
        let temperature = defaults.object(forKey: "temperature") as? Double ?? 0.7
        let maxResponseTokens = defaults.object(forKey: "maxTokens") as? Int ?? 2048
        return (
            temperature: limits.temperature(temperature),
            maximumResponseTokens: limits.responseLength(maxResponseTokens)
        )
    }

    var generationOptions: GenerationOptions {
        let parameters = generationParameters
        return GenerationOptions(
            temperature: parameters.temperature,
            maximumResponseTokens: parameters.maximumResponseTokens
        )
    }

    /// Formatted Markdown representation of the active structured or freeform result for copy/share.
    var formattedResultMarkdown: String? {
        if let recipe = generatedRecipe {
            var lines = [
                "# \(recipe.name)",
                "",
                "\(recipe.cuisine) · \(recipe.prepTimeMinutes) min · \(recipe.servings) servings · \(recipe.difficulty.rawValue.capitalized)",
                "",
                "## Ingredients"
            ]
            lines += recipe.ingredients.map { "- \($0)" }
            lines += ["", "## Instructions"]
            for (index, step) in recipe.instructions.enumerated() {
                lines.append("\(index + 1). \(step)")
            }
            return lines.joined(separator: "\n")
        }
        if let book = generatedBook {
            return [
                "# \(book.title)",
                "by \(book.author) (\(book.genre.rawValue.capitalized))",
                "",
                book.description,
                "",
                "## Why this book?",
                book.recommendation
            ].joined(separator: "\n")
        }
        if let itinerary = generatedItinerary {
            var lines = [
                "# \(itinerary.destination)",
                "\(itinerary.duration) days · \(itinerary.budget.rawValue.capitalized)"
            ]
            for plan in itinerary.activities {
                lines += [
                    "",
                    "## Day \(plan.day)",
                    "- Morning: \(plan.morning)",
                    "- Afternoon: \(plan.afternoon)",
                    "- Evening: \(plan.evening)"
                ]
            }
            if !itinerary.accommodations.isEmpty {
                lines += ["", "## Recommended Accommodations"]
                lines += itinerary.accommodations.map { "- \($0)" }
            }
            return lines.joined(separator: "\n")
        }
        if let story = generatedStory {
            var lines = [
                "# \(story.title)",
                "Genre: \(story.genre.rawValue.capitalized)",
                "",
                "## Protagonist",
                story.protagonist,
                "",
                "## Setting",
                story.setting,
                "",
                "## Conflict",
                story.conflict
            ]
            if !story.themes.isEmpty {
                lines += ["", "## Themes"]
                lines += story.themes.map { "- \($0)" }
            }
            return lines.joined(separator: "\n")
        }
        if let business = generatedBusiness {
            var lines = [
                "# \(business.name)",
                "",
                business.description,
                "",
                "## Target Market",
                business.targetMarket,
                "",
                "## Revenue Model",
                business.revenueModel,
                "",
                "## Startup Cost",
                business.estimatedStartupCost
            ]
            if !business.advantages.isEmpty {
                lines += ["", "## Key Advantages"]
                lines += business.advantages.map { "- \($0)" }
            }
            if let timeline = business.timeline {
                lines += ["", "## Timeline", timeline]
            }
            return lines.joined(separator: "\n")
        }
        if let email = generatedEmail {
            return [
                "Subject: \(email.subject)",
                "",
                email.greeting,
                "",
                email.body,
                "",
                email.closing
            ].joined(separator: "\n")
        }
        if let review = generatedReview {
            var lines = [
                "# \(review.productName) (\(review.rating)/5)",
                "",
                review.reviewText
            ]
            if !review.pros.isEmpty {
                lines += ["", "## Pros"]
                lines += review.pros.map { "- \($0)" }
            }
            if !review.cons.isEmpty {
                lines += ["", "## Cons"]
                lines += review.cons.map { "- \($0)" }
            }
            lines += ["", review.wouldRecommend ? "Verdict: Would Recommend" : "Verdict: Would Not Recommend"]
            return lines.joined(separator: "\n")
        }
        if let text = lastGeneratedContent as? String, !text.isEmpty {
            return text
        }
        return nil
    }

    /// Serializes requests and checks availability each time, including after Settings changes.
    /// The operation seam lets lifecycle tests run without invoking the on-device model.
    func generate<Value>(
        prompt: String,
        publish: @MainActor (Value) -> Void = { _ in },
        operation: @MainActor () async throws -> Value
    ) async -> Value? {
        guard !isLoading, !Task.isCancelled,
              prompt.contains(where: { !$0.isWhitespace && !$0.isNewline }) else { return nil }
        clearResults()
        let revision = resultRevision

        switch service.availability {
        case .available:
            break
        case .unavailable(let reason):
            errorMessage = ModelUnavailabilityReason(reason).descriptionText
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
        let options = generationOptions
        return await generate(prompt: prompt, publish: { text in
            self.lastGeneratedContent = text
        }, operation: {
            try await self.service.makeSession(instructions: "").respond(to: prompt, options: options)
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
