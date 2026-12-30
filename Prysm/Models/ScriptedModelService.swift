//
//  ScriptedModelService.swift
//  Prysm
//
//  A stand-in for the on-device model, for tests
//

import Foundation
import FoundationModels
import Observation

#if DEBUG
/// Answers from a fixed script instead of running inference.
///
/// The on-device model is unavailable on CI, so tests launch the app with
/// `launchArgument`. Only the model's text, timing, errors, availability and
/// context size are scripted; the view model, storage and views are the real
/// ones. It says nothing about answer quality, speed, guardrails, or how
/// Apple's framework leaves a transcript after an error. Debug builds only.
final class ScriptedModelService: ModelService {

    /// Launch argument that chooses a script by its raw value.
    static let launchArgument = "-uiTestModel"

    /// Slow enough for a UI test on a loaded machine to see an answer grow.
    static let uiTestChunkDelay = Duration.milliseconds(1500)

    enum Script: String {
        /// Quotes the prompt and says how many earlier messages the session held.
        case reply
        /// Sends three chunks, then nothing until cancelled.
        case hold
        /// Sends nothing until cancelled.
        case silent
        /// Sends a new paragraph with every chunk until cancelled.
        case endless
        /// Fails the first message, then behaves as `reply`.
        case failOnce = "fail-once"
        /// Overflows on the first message, then behaves as `reply`.
        case overflowOnce = "overflow-once"
    }

    struct Request {
        let prompt: String
        let options: GenerationOptions
        /// What the session held before this prompt.
        let transcript: Transcript
    }

    var script: Script
    var availability: SystemLanguageModel.Availability
    var contextSize: Int
    /// Whether a session still holds a prompt that failed. Apple's sessions can do either.
    var keepsFailedPrompts = true
    /// Fails conversation summaries, and nothing else.
    var failsSummaries = false
    /// Never finishes conversation summaries.
    var holdsSummaries = false
    /// Keeps answering after being cancelled, as a slow model could.
    var ignoresCancellation = false
    /// Throws `CancellationError` on the next chat request, simulating external cancellation.
    var cancelsNextResponse = false
    /// Runs after each chunk is sent, with its position. The answer waits for it.
    var onChunk: (Int) async -> Void = { _ in }
    /// Runs once an answer is in the transcript, before the chat is told.
    var onAnswer: () -> Void = {}

    /// Chat messages received, oldest first.
    private(set) var requests: [Request] = []
    private(set) var summaryCount = 0

    fileprivate let chunkDelay: Duration
    private var hasFailed = false

    init(
        _ script: Script = .reply,
        availability: SystemLanguageModel.Availability = .available,
        contextSize: Int = 4096,
        chunkDelay: Duration = .zero
    ) {
        self.script = script
        self.availability = availability
        self.contextSize = contextSize
        self.chunkDelay = chunkDelay
    }

    /// The requested script, or nil when the argument is absent. A missing or
    /// unknown value means `reply`, so a typo cannot reach the real model.
    static func script(in arguments: [String]) -> Script? {
        guard let index = arguments.firstIndex(of: launchArgument) else { return nil }
        guard arguments.indices.contains(index + 1) else { return .reply }
        return Script(rawValue: arguments[index + 1]) ?? .reply
    }

    /// The chunks `reply` sends. `hold` stops after the third.
    static func chunks(answering prompt: String, earlierMessages: Int) -> [String] {
        ["You asked:", " “\(prompt)”.", " Earlier messages:", " \(earlierMessages)."]
    }

    func makeSession(instructions: String) -> any ModelSession {
        let entries: [Transcript.Entry] = instructions.isEmpty ? [] : [
            .instructions(Transcript.Instructions(
                id: UUID().uuidString,
                segments: [.text(Transcript.TextSegment(content: instructions))],
                toolDefinitions: []
            ))
        ]
        return ScriptedModelSession(service: self, transcript: Transcript(entries: entries))
    }

    func makeSession(transcript: Transcript) -> any ModelSession {
        ScriptedModelSession(service: self, transcript: transcript)
    }

    func generate<Content: Generable & Sendable>(
        _ type: Content.Type,
        from prompt: String,
        instructions: String?
    ) async throws -> Content {
        let content: Any
        if type == ConversationSummary.self {
            summaryCount += 1
            if holdsSummaries { try await Self.waitUntilCancelled() }
            if failsSummaries { throw ModelError.contextWindowExceeded }
            content = ConversationSummary(
                summary: "Scripted summary",
                keyTopics: ["Scripted topic"],
                userPreferences: []
            )
        } else if type == Recipe.self {
            content = Recipe(
                name: "Scripted \(prompt)",
                cuisine: "Italian",
                difficulty: .easy,
                prepTimeMinutes: 20,
                servings: 2,
                ingredients: ["200 g pasta"],
                instructions: ["Boil the pasta."]
            )
        } else if type == BookRecommendation.self {
            content = BookRecommendation(
                title: "Scripted \(prompt)",
                author: "Ada Lovelace",
                description: "A concise scripted recommendation tailored to \(prompt).",
                genre: .sciFi,
                recommendation: "Combines thoughtful craft with fast pacing."
            )
        } else if type == TravelItinerary.self {
            content = TravelItinerary(
                destination: prompt,
                duration: 2,
                budget: .moderate,
                activities: [
                    DayPlan(
                        day: 1,
                        morning: "Explore the historic district",
                        afternoon: "Visit local cafes and markets",
                        evening: "Enjoy a neighborhood dinner"
                    )
                ],
                accommodations: ["Central Boutique Hotel"]
            )
        } else if type == StoryOutline.self {
            content = StoryOutline(
                title: "Scripted \(prompt)",
                protagonist: "A curious inventor",
                conflict: "A mysterious signal interrupts the town clock",
                setting: "A misty coastal observatory",
                genre: .mystery,
                themes: ["curiosity", "resilience"]
            )
        } else if type == BusinessIdea.self {
            content = BusinessIdea(
                name: "Scripted \(prompt)",
                description: "A privacy-first local utility focused on \(prompt).",
                targetMarket: "Independent builders and small teams",
                revenueModel: "One-time purchase with optional pro pack",
                advantages: ["Runs locally", "Zero subscription fatigue"],
                estimatedStartupCost: "$2,500",
                timeline: "3 months to MVP"
            )
        } else if type == EmailDraft.self {
            content = EmailDraft(
                subject: "Re: \(prompt)",
                greeting: "Hi there,",
                body: "Thank you for the update regarding \(prompt). Everything is on track.",
                closing: "Best regards,",
                tone: .professional
            )
        } else if type == ProductReview.self {
            content = ProductReview(
                productName: prompt,
                rating: 4,
                reviewText: "Well-built and reliable for everyday use with thoughtful ergonomics.",
                wouldRecommend: true,
                pros: ["Solid build", "Clean design"],
                cons: ["Premium price"]
            )
        } else {
            // No script for this type yet.
            throw ModelError.unsupportedGuide
        }
        try await Task.sleep(for: chunkDelay)
        guard let result = content as? Content else { throw ModelError.decodingFailure }
        return result
    }

    fileprivate func receive(_ request: Request) throws {
        requests.append(request)
        if cancelsNextResponse {
            cancelsNextResponse = false
            throw CancellationError()
        }
        guard !hasFailed else { return }
        switch script {
        case .failOnce:
            hasFailed = true
            throw ModelError.rateLimited
        case .overflowOnce:
            hasFailed = true
            throw ModelError.contextWindowExceeded
        case .reply, .hold, .silent, .endless:
            break
        }
    }

    fileprivate func pause() async throws {
        do {
            try await Task.sleep(for: chunkDelay)
        } catch {
            if !ignoresCancellation { throw error }
        }
    }

    fileprivate static func waitUntilCancelled() async throws {
        while true {
            try await Task.sleep(for: .seconds(3600))
        }
    }
}

@Observable
private final class ScriptedModelSession: ModelSession {
    private(set) var transcript: Transcript
    @ObservationIgnored private let service: ScriptedModelService

    init(service: ScriptedModelService, transcript: Transcript) {
        self.service = service
        self.transcript = transcript
    }

    func streamResponse(
        to prompt: String,
        options: GenerationOptions,
        onPartial: (String) -> Void
    ) async throws {
        _ = try await answer(prompt, options: options, onPartial: onPartial)
    }

    func respond(to prompt: String, options: GenerationOptions) async throws -> String {
        try await answer(prompt, options: options, onPartial: { _ in })
    }

    func rate(_ sentiment: LanguageModelFeedback.Sentiment) {}

    private func answer(
        _ prompt: String,
        options: GenerationOptions,
        onPartial: (String) -> Void
    ) async throws -> String {
        let before = transcript
        append(.prompt(Transcript.Prompt(
            id: UUID().uuidString,
            segments: [.text(Transcript.TextSegment(content: prompt))]
        )))

        do {
            try service.receive(.init(prompt: prompt, options: options, transcript: before))
            if service.script == .silent { try await ScriptedModelService.waitUntilCancelled() }

            let earlierMessages = ConversationDisplay.conversationEntries(in: Array(before)).count
            let chunks = ScriptedModelService.chunks(answering: prompt, earlierMessages: earlierMessages)
            var text = ""
            for (index, chunk) in (service.script == .hold ? chunks.dropLast() : chunks[...]).enumerated() {
                try await service.pause()
                text += chunk
                onPartial(text)
                await service.onChunk(index)
            }
            if service.script == .hold { try await ScriptedModelService.waitUntilCancelled() }
            while service.script == .endless {
                // Never faster than this, so that a test without a delay cannot spin
                try await Task.sleep(for: max(service.chunkDelay, .milliseconds(10)))
                text += "\n\nAnd another paragraph."
                onPartial(text)
            }

            try await service.pause()
            append(.response(Transcript.Response(
                id: UUID().uuidString,
                assetIDs: [],
                segments: [.text(Transcript.TextSegment(content: text))]
            )))
            service.onAnswer()
            return text
        } catch {
            if !service.keepsFailedPrompts { transcript = before }
            throw error
        }
    }

    private func append(_ entry: Transcript.Entry) {
        transcript = Transcript(entries: Array(transcript) + [entry])
    }
}
#endif
