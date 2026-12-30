//
//  ExampleType.swift
//  Prism
//
//  Based on Foundation-Models-Framework-Example
//

import Foundation
import SwiftUI

nonisolated enum ExampleType: String, CaseIterable, Identifiable, Sendable {
    case recipes = "recipes"
    case bookRecommendations = "book_recommendations"
    case travelPlanning = "travel_planning"
    case creativeWriting = "creative_writing"
    case businessIdeas = "business_ideas"
    case emailDrafts = "email_drafts"
    case productReviews = "product_reviews"
    case quickChat = "quick_chat"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .recipes:
            return "Recipe Ideas"
        case .bookRecommendations:
            return "Book Finder"
        case .travelPlanning:
            return "Travel Planner"
        case .creativeWriting:
            return "Story Creator"
        case .businessIdeas:
            return "Business Ideas"
        case .emailDrafts:
            return "Email Writer"
        case .productReviews:
            return "Review Generator"
        case .quickChat:
            return "Quick Chat"
        }
    }

    var subtitle: String {
        switch self {
        case .recipes:
            return "Get personalized recipe suggestions"
        case .bookRecommendations:
            return "Discover your next great read"
        case .travelPlanning:
            return "Plan your perfect trip"
        case .creativeWriting:
            return "Generate story ideas and outlines"
        case .businessIdeas:
            return "Brainstorm startup concepts"
        case .emailDrafts:
            return "Draft professional emails"
        case .productReviews:
            return "Create detailed product reviews"
        case .quickChat:
            return "Quick questions and answers"
        }
    }

    var icon: String {
        switch self {
        case .recipes:
            return "frying.pan"
        case .bookRecommendations:
            return "book"
        case .travelPlanning:
            return "airplane"
        case .creativeWriting:
            return "pencil.and.outline"
        case .businessIdeas:
            return "lightbulb"
        case .emailDrafts:
            return "envelope"
        case .productReviews:
            return "star.leadinghalf.filled"
        case .quickChat:
            return "bubble.left.and.bubble.right"
        }
    }

    var accentColor: Color {
        switch self {
        case .recipes:
            return .orange
        case .bookRecommendations:
            return .purple
        case .travelPlanning:
            return .blue
        case .creativeWriting:
            return .pink
        case .businessIdeas:
            return .green
        case .emailDrafts:
            return .indigo
        case .productReviews:
            return .yellow
        case .quickChat:
            return .cyan
        }
    }

    var placeholderText: String {
        switch self {
        case .recipes:
            return "E.g., A healthy dinner recipe with chicken and vegetables"
        case .bookRecommendations:
            return "E.g., Science fiction books similar to Dune"
        case .travelPlanning:
            return "E.g., 5-day trip to Tokyo on a moderate budget"
        case .creativeWriting:
            return "E.g., A mystery story set in a haunted library"
        case .businessIdeas:
            return "E.g., Online business ideas for creative professionals"
        case .emailDrafts:
            return "E.g., Follow-up email after job interview"
        case .productReviews:
            return "E.g., Review for noise-canceling headphones"
        case .quickChat:
            return "Ask me anything..."
        }
    }

    /// One-tap starter prompts so people can explore each capability without typing from scratch.
    var samplePrompts: [String] {
        switch self {
        case .recipes:
            return [
                "A 30-minute Mediterranean salmon bowl with roasted vegetables",
                "Cozy vegetarian lentil soup for a rainy evening"
            ]
        case .bookRecommendations:
            return [
                "Thoughtful science fiction novels like Project Hail Mary",
                "Accessible non-fiction books about architectural design"
            ]
        case .travelPlanning:
            return [
                "4-day autumn itinerary in Kyoto focused on food and walking",
                "Long weekend road trip along the Oregon coast"
            ]
        case .creativeWriting:
            return [
                "A clockmaker discovers a pocket watch that runs backwards",
                "A lighthouse keeper receives an unexpected radio signal"
            ]
        case .businessIdeas:
            return [
                "Local subscription services for busy pet owners",
                "Privacy-first productivity tools for independent designers"
            ]
        case .emailDrafts:
            return [
                "Polite follow-up after a final-round product design interview",
                "Concise project update sharing a one-week launch adjustment"
            ]
        case .productReviews:
            return [
                "Balanced review of lightweight noise-canceling travel headphones",
                "Honest review of an ergonomic mechanical keyboard for daily writing"
            ]
        case .quickChat:
            return [
                "Explain how solar eclipses happen in three clear sentences",
                "Compare cold brew and iced pour-over coffee"
            ]
        }
    }
}