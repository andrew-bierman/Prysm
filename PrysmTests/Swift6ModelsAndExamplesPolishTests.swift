//
//  Swift6ModelsAndExamplesPolishTests.swift
//  PrysmTests
//

import Foundation
import Testing
@testable import Prysm

private nonisolated func assertSendable<T: Sendable>(_: T.Type) {}

@Suite("Swift 6 Sendable models and Equatable Examples result views")
struct Swift6ModelsAndExamplesPolishTests {

    @Test("Pure domain value types conform to Sendable and work off the main actor")
    nonisolated func testNonisolatedSendableModels() {
        assertSendable(ScrollFollowing.self)
        assertSendable(ScrollFollowing.Position.self)
        assertSendable(GenerationLimits.self)
        assertSendable(TabSelection.self)
        assertSendable(ExampleType.self)
        assertSendable(ChatMessage.self)

        let limits = GenerationLimits(contextSize: 4096)
        #expect(limits.temperature(.nan) == GenerationLimits.defaultTemperature)
        #expect(limits.temperature(.infinity) == GenerationLimits.defaultTemperature)
        #expect(limits.temperature(-.infinity) == GenerationLimits.defaultTemperature)

        var following = ScrollFollowing()
        following.update(
            from: .init(visibleEnd: 1000, contentHeight: 1000, containerHeight: 600),
            to: .init(visibleEnd: 700, contentHeight: 1000, containerHeight: 600)
        )
        #expect(following.showsJumpToBottom)
        following.jumpToBottom()
        #expect(!following.showsJumpToBottom)
    }

    @MainActor
    @Test("Structured example result views compare equal by underlying model")
    func testEquatableResultViews() {
        let recipeA = Recipe(
            name: "Pasta",
            cuisine: "Italian",
            difficulty: .easy,
            prepTimeMinutes: 15,
            servings: 2,
            ingredients: ["Pasta"],
            instructions: ["Boil"]
        )
        let recipeB = Recipe(
            name: "Soup",
            cuisine: "French",
            difficulty: .medium,
            prepTimeMinutes: 30,
            servings: 4,
            ingredients: ["Onion"],
            instructions: ["Simmer"]
        )
        #expect(RecipeResultView(recipe: recipeA) == RecipeResultView(recipe: recipeA))
        #expect(RecipeResultView(recipe: recipeA) != RecipeResultView(recipe: recipeB))

        let email = EmailDraft(
            subject: "Update",
            greeting: "Hi",
            body: "Shipped.",
            closing: "Thanks",
            tone: .professional
        )
        #expect(EmailResultView(email: email) == EmailResultView(email: email))

        let review = ProductReview(
            productName: "Prysm",
            rating: 5,
            reviewText: "Fast and private.",
            wouldRecommend: true,
            pros: ["Local"],
            cons: []
        )
        #expect(ReviewResultView(review: review) == ReviewResultView(review: review))

        let itinerary = TravelItinerary(
            destination: "Kyoto",
            duration: 1,
            budget: .moderate,
            activities: [
                DayPlan(day: 1, morning: "Temple", afternoon: "Market", evening: "Ramen")
            ],
            accommodations: ["Ryokan"]
        )
        #expect(TravelResultView(itinerary: itinerary) == TravelResultView(itinerary: itinerary))
    }
}
