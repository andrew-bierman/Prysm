//
//  ChatViewModel.swift
//  Prism
//
//  Based on Foundation-Models-Framework-Example
//

import Foundation
import FoundationModels
import Observation

@Observable
final class ChatViewModel {

    // MARK: - Published Properties

    var isLoading: Bool = false
    var isSummarizing: Bool = false
    var isApplyingWindow: Bool = false
    var streamingResponseText: String?
    var sessionCount: Int = 1
    var baseInstructions: String = AppConfig.assistantInstructions

    var instructions: String {
        Self.resolveInstructions(baseInstructions: baseInstructions)
    }

    private static func resolveInstructions(baseInstructions: String) -> String {
        var fullInstructions = ""

        // Only use base instructions if enabled
        let useBaseInstructions = UserDefaults.standard.object(forKey: "useBaseInstructions") as? Bool ?? true
        if useBaseInstructions {
            fullInstructions = baseInstructions
        }

        // Add custom instructions if enabled
        if UserDefaults.standard.bool(forKey: "useCustomInstructions") {
            if let customInstructions = UserDefaults.standard.string(forKey: "customInstructions"), !customInstructions.isEmpty {
                if !fullInstructions.isEmpty {
                    fullInstructions += "\n\n"
                }
                fullInstructions += "User's custom instructions:\n" + customInstructions
            }
        }

        return fullInstructions
    }
    var errorMessage: String?
    var showError: Bool = false

    // MARK: - Public Properties

    private(set) var session: LanguageModelSession

    // MARK: - Feedback State

    private(set) var feedbackState: [Transcript.Entry.ID: LanguageModelFeedback.Sentiment] = [:]

    // MARK: - Conversation Display

    private var conversationDisplay = ConversationDisplay()

    /// Entries shown in the chat view: conversation history archived from
    /// replaced sessions followed by the live session transcript.
    var displayedEntries: [Transcript.Entry] {
        conversationDisplay.displayedEntries(with: Array(session.transcript))
    }

    /// Archives conversation entries from a transcript before its session is replaced.
    @MainActor
    func archiveConversationForDisplay(from entries: [Transcript.Entry]) {
        conversationDisplay.archive(from: entries)
    }

    @MainActor
    private func archiveCurrentSessionForDisplay() {
        archiveConversationForDisplay(from: Array(session.transcript))
    }

    // MARK: - Sliding Window Configuration
    private let windowThreshold = 0.75
    private var activeSessionGeneration: UInt64 = 0

    // MARK: - Generation Options (read from UserDefaults / @AppStorage)

    /// Reads the current generation options from UserDefaults, matching keys set by GenerationOptionsView.
    private var generationOptions: GenerationOptions {
        let defaults = UserDefaults.standard

        let temperature = defaults.object(forKey: "temperature") as? Double ?? 0.7
        let maxResponseTokens = defaults.object(forKey: "maxTokens") as? Int ?? 2048

        return GenerationOptions(
            temperature: temperature,
            maximumResponseTokens: maxResponseTokens
        )
    }

    /// Whether to stream responses (set in GenerationOptionsView).
    private var streamResponses: Bool {
        let defaults = UserDefaults.standard
        return defaults.object(forKey: "streamResponses") as? Bool ?? true
    }

    /// Whether to auto-summarize when context window is exceeded (set in GenerationOptionsView).
    private var autoSummarize: Bool {
        let defaults = UserDefaults.standard
        return defaults.object(forKey: "autoSummarize") as? Bool ?? true
    }

    /// Context window size for sliding window logic (set in GenerationOptionsView).
    private var contextWindowSize: Int {
        let defaults = UserDefaults.standard
        let value = defaults.integer(forKey: "contextWindowSize")
        return value > 0 ? value : 4096
    }

    /// Target window size is half the context window, used when trimming history.
    private var targetWindowSize: Int {
        return contextWindowSize / 2
    }

    /// Tokens left for conversation history once the instructions are counted.
    private var historyTokenBudget: Int {
        max(0, targetWindowSize - estimateTokens(instructions))
    }

    // MARK: - Dependencies

    /// Where the chat is saved between launches. Nil keeps it in memory only.
    @ObservationIgnored private let store: ConversationStore?
    @ObservationIgnored private let availability: () -> SystemLanguageModel.Availability
    @ObservationIgnored private var hasAttemptedRestore = false

    // MARK: - Initialization

    init(
        store: ConversationStore? = nil,
        availability: @escaping () -> SystemLanguageModel.Availability = { SystemLanguageModel.default.availability }
    ) {
        self.store = store
        self.availability = availability
        let initialInstructions = Self.resolveInstructions(baseInstructions: AppConfig.assistantInstructions)
        self.session = LanguageModelSession(
            instructions: Instructions(initialInstructions)
        )
    }

    init(
        session: LanguageModelSession,
        store: ConversationStore? = nil,
        availability: @escaping () -> SystemLanguageModel.Availability = { SystemLanguageModel.default.availability }
    ) {
        self.store = store
        self.availability = availability
        self.session = session
    }

    // MARK: - Persistence

    /// Brings back the chat saved by an earlier launch. Only the first call does
    /// anything, and only in the window that gets to own the store.
    @MainActor
    func restoreSavedConversation() {
        guard !hasAttemptedRestore else { return }
        hasAttemptedRestore = true

        guard let store, store.claim(for: self) else { return }

        // A chat that already has messages (a UI test seed) wins over the saved one
        guard !hasConversationHistory else {
            persistConversation()
            return
        }

        let savedEntries = store.load()
        guard !savedEntries.isEmpty else { return }

        // Show everything, but give the model only the turns that fit its context
        archiveConversationForDisplay(from: savedEntries)

        let currentInstructions = instructions
        var sessionEntries: [Transcript.Entry] = []
        if !currentInstructions.isEmpty {
            sessionEntries.append(.instructions(Transcript.Instructions(
                id: UUID().uuidString,
                segments: [.text(Transcript.TextSegment(content: currentInstructions))],
                toolDefinitions: []
            )))
        }
        sessionEntries += ConversationDisplay.recentTurns(in: savedEntries, tokenBudget: historyTokenBudget)
        session = LanguageModelSession(transcript: Transcript(entries: sessionEntries))
    }

    /// Saves the chat up to its last response. An unanswered prompt alone is not
    /// worth restoring and must not replace a saved chat.
    @MainActor
    func persistConversation() {
        // Claiming lets a window that was open second take over once the first is gone
        guard let store, store.claim(for: self) else { return }
        let entries = ConversationDisplay.answeredEntries(in: displayedEntries)
        guard !entries.isEmpty else { return }
        store.save(entries)
    }

    @MainActor
    private func deleteSavedConversation() {
        guard let store, store.claim(for: self) else { return }
        store.delete()
    }

    // MARK: - Public Methods

    static func availabilityErrorMessage(for reason: SystemLanguageModel.Availability.UnavailableReason) -> String {
        switch reason {
        case .deviceNotEligible:
            return "This device does not support Apple Intelligence. Prysm requires an Apple silicon Mac, iPhone 15 Pro or later, or iPad with A17 Pro / M1 or newer."
        case .appleIntelligenceNotEnabled:
            return "Apple Intelligence is turned off. Enable Apple Intelligence in System Settings / Settings to chat with Prysm."
        case .modelNotReady:
            return "Apple Intelligence models are still downloading. Please wait for the download to finish and try again."
        @unknown default:
            return "Apple Intelligence is currently unavailable. Please try again later."
        }
    }

    /// Sends a message and waits for the response.
    ///
    /// Returns false when the message was not answered and the caller should give
    /// the text back. Cancelled sends, and sends superseded by clearing or
    /// refreshing the chat, return true because their text is no longer wanted.
    @MainActor
    @discardableResult
    func sendMessage(_ content: String) async -> Bool {
        guard !isLoading, !isApplyingWindow, !isSummarizing else { return false }

        if case .unavailable(let reason) = availability() {
            errorMessage = Self.availabilityErrorMessage(for: reason)
            showError = true
            return false
        }

        let generation = activeSessionGeneration
        isLoading = true
        streamingResponseText = nil
        defer {
            if activeSessionGeneration == generation {
                isLoading = false
                streamingResponseText = nil
            }
        }

        let isHandled = await generateResponse(to: content, generation: generation)

        // A cleared or refreshed chat must not be written back to disk
        if activeSessionGeneration == generation {
            persistConversation()
        }
        return isHandled
    }

    /// Returns false only when generation failed, matching `sendMessage`.
    @MainActor
    private func generateResponse(to content: String, generation: UInt64) async -> Bool {
        do {
            // Check if we need to apply sliding window BEFORE sending
            if shouldApplyWindow() {
                await applySlidingWindow(for: generation)
            }

            try await respond(to: content, generation: generation)
            return true
        } catch is CancellationError {
            return true
        } catch LanguageModelSession.GenerationError.exceededContextWindowSize {
            guard activeSessionGeneration == generation else { return true }
            // Fallback: Handle context window exceeded by summarizing and creating new session
            return await handleContextWindowExceeded(userMessage: content, generation: generation)
        } catch {
            guard activeSessionGeneration == generation else { return true }
            // Handle other errors by showing an error message
            discardUnansweredPrompts()
            errorMessage = handleFoundationModelsError(error)
            showError = true
            return false
        }
    }

    @MainActor
    func submitFeedback(for entryID: Transcript.Entry.ID, sentiment: LanguageModelFeedback.Sentiment) {
        // Store the feedback state
        feedbackState[entryID] = sentiment

        // Use the new session method to log feedback attachment
        _ = session.logFeedbackAttachment(sentiment: sentiment)
    }

    @MainActor
    func getFeedback(for entryID: Transcript.Entry.ID) -> LanguageModelFeedback.Sentiment? {
        return feedbackState[entryID]
    }

    @MainActor
    func clearChat() {
        activeSessionGeneration &+= 1
        isLoading = false
        isSummarizing = false
        isApplyingWindow = false
        streamingResponseText = nil
        sessionCount = 1
        feedbackState.removeAll()
        conversationDisplay.clear()
        deleteSavedConversation()
        session = LanguageModelSession(
            instructions: Instructions(instructions)
        )
    }

    @MainActor
    func updateInstructions(_ newInstructions: String) {
        activeSessionGeneration &+= 1
        isLoading = false
        isSummarizing = false
        isApplyingWindow = false
        streamingResponseText = nil
        baseInstructions = newInstructions
        conversationDisplay.clear()
        deleteSavedConversation()
        session = LanguageModelSession(
            instructions: Instructions(instructions)
        )
    }

    var hasConversationHistory: Bool {
        !displayedEntries.isEmpty
    }

    @MainActor
    @discardableResult
    func applyInstructionsIfEmpty() -> Bool {
        guard !hasConversationHistory else { return false }
        // This window has no chat of its own, so there is nothing to delete. It
        // may have just become able to claim the store from a closed window.
        replaceSession()
        return true
    }

    @MainActor
    func refreshSession() {
        deleteSavedConversation()
        replaceSession()
    }

    @MainActor
    private func replaceSession() {
        activeSessionGeneration &+= 1
        isLoading = false
        isSummarizing = false
        isApplyingWindow = false
        streamingResponseText = nil
        conversationDisplay.clear()
        // Refresh the session with potentially updated custom instructions
        session = LanguageModelSession(
            instructions: Instructions(instructions)
        )
    }

    /// Drops trailing prompts that never got a response, so a message handed
    /// back to the user is not shown, or sent to the model, a second time.
    @MainActor
    func discardUnansweredPrompts() {
        var entries = Array(session.transcript)
        let originalCount = entries.count
        while let last = entries.last, case .prompt = last {
            entries.removeLast()
        }
        guard entries.count != originalCount else { return }
        session = LanguageModelSession(transcript: Transcript(entries: entries))
    }

    func formattedTranscriptForExport() -> String {
        createConversationText(from: displayedEntries)
    }

    // MARK: - Sliding Window Implementation

    private func shouldApplyWindow() -> Bool {
        return session.transcript.isApproachingLimit(threshold: windowThreshold, maxTokens: contextWindowSize)
    }

    @MainActor
    private func applySlidingWindow(for generation: UInt64) async {
        isApplyingWindow = true
        defer {
            if activeSessionGeneration == generation {
                isApplyingWindow = false
            }
        }

        // Pick from the visible conversation, not the session transcript: after an
        // earlier trim that session's instructions already hold older history,
        // which would use up the budget and drop every recent turn.
        let budget = historyTokenBudget
        var recentEntries = ConversationDisplay.recentTurns(in: displayedEntries, tokenBudget: budget)
        // If not even the last turn fits whole, its reply alone beats no context
        if recentEntries.isEmpty,
           let lastReply = ConversationDisplay.answeredEntries(in: displayedEntries).last,
           lastReply.estimatedTokenCount <= budget {
            recentEntries = [lastReply]
        }
        let conversationHistory = createConversationText(from: recentEntries)

        guard activeSessionGeneration == generation else { return }

        archiveCurrentSessionForDisplay()

        // Create new session with kept history embedded in instructions
        // so the model retains context from the recent conversation
        if conversationHistory.isEmpty {
            session = LanguageModelSession(instructions: Instructions(instructions))
        } else {
            let contextInstructions = """
            \(instructions)

            You are continuing a conversation with the user. Here is the recent conversation history you should remember and continue from:

            RECENT CONVERSATION HISTORY:
            \(conversationHistory)

            Continue the conversation naturally, maintaining context from the history above.
            """
            session = LanguageModelSession(instructions: Instructions(contextInstructions))
        }

        sessionCount += 1
    }

    // MARK: - Private Methods (Existing)

    private func handleFoundationModelsError(_ error: Error) -> String {
        FoundationModelsErrorHandler.userMessage(for: error)
    }

    /// Returns false when recovery failed and the message is still unanswered.
    @MainActor
    private func handleContextWindowExceeded(userMessage: String, generation: UInt64) async -> Bool {
        // The summary request has the same context limit as the chat, so it can
        // only cover recent turns.
        let turnsToSummarize = autoSummarize
            ? ConversationDisplay.recentTurns(in: displayedEntries, tokenBudget: min(targetWindowSize, 2048))
            : []

        do {
            var summary: ConversationSummary?
            if !turnsToSummarize.isEmpty {
                isSummarizing = true
                defer {
                    if activeSessionGeneration == generation {
                        isSummarizing = false
                    }
                }

                do {
                    summary = try await generateConversationSummary(of: turnsToSummarize)
                } catch let error as CancellationError {
                    throw error
                } catch {
                    // Token counts are estimates, so the summary can overflow too. Go on
                    // without it: keeping the full session would fail every later send.
                }
            }

            guard activeSessionGeneration == generation else { return true }
            // The retry sends the prompt again; archiving the failed one would show it twice
            discardUnansweredPrompts()
            if let summary {
                createNewSessionWithContext(summary: summary)
            } else {
                // Nothing to summarize with: start a fresh session and retry
                archiveCurrentSessionForDisplay()
                session = LanguageModelSession(instructions: Instructions(instructions))
                sessionCount += 1
            }

            try await respond(to: userMessage, generation: generation)
            return true
        } catch is CancellationError {
            return true
        } catch {
            guard activeSessionGeneration == generation else { return true }
            discardUnansweredPrompts()
            errorMessage = handleFoundationModelsError(error)
            showError = true
            return false
        }
    }

    private func createConversationText(from entries: [Transcript.Entry]) -> String {
        return entries.compactMap { entry in
            switch entry {
            case .prompt(let prompt):
                let text = prompt.segments.compactMap { segment in
                    if case .text(let textSegment) = segment {
                        return textSegment.content
                    }
                    return nil
                }.joined(separator: " ")
                return "User: \(text)"
            case .response(let response):
                let text = response.segments.compactMap { segment in
                    if case .text(let textSegment) = segment {
                        return textSegment.content
                    }
                    return nil
                }.joined(separator: " ")
                return "Assistant: \(text)"
            default:
                return nil
            }
        }.joined(separator: "\n\n")
    }

    @MainActor
    private func generateConversationSummary(of entries: [Transcript.Entry]) async throws -> ConversationSummary {
        let summarySession = LanguageModelSession(
            instructions: Instructions(
                "You are an expert at summarizing conversations. Create comprehensive summaries that preserve all important context and details."
            )
        )

        let conversationText = createConversationText(from: entries)
        let summaryPrompt = """
      Please summarize the following entire conversation comprehensively. Include all key points, topics discussed, user preferences, and important context that would help continue the conversation naturally:

      \(conversationText)
      """

        let summaryResponse = try await summarySession.respond(
            to: Prompt(summaryPrompt),
            generating: ConversationSummary.self
        )

        return summaryResponse.content
    }

    private func createNewSessionWithContext(summary: ConversationSummary) {
        let contextInstructions = """
      \(instructions)

      You are continuing a conversation with a user. Here's a summary of your previous conversation:

      CONVERSATION SUMMARY:
      \(summary.summary)

      KEY TOPICS DISCUSSED:
      \(summary.keyTopics.map { "• \($0)" }.joined(separator: "\n"))

      USER PREFERENCES/REQUESTS:
      \(summary.userPreferences.map { "• \($0)" }.joined(separator: "\n"))

      Continue the conversation naturally, referencing this context when relevant. The user's next message is a continuation of your previous discussion.
      """

        archiveCurrentSessionForDisplay()
        session = LanguageModelSession(instructions: Instructions(contextInstructions))
        sessionCount += 1
    }

    @MainActor
    private func respond(to userMessage: String, generation: UInt64) async throws {
        guard activeSessionGeneration == generation else { return }
        let options = generationOptions

        if streamResponses {
            let responseStream = session.streamResponse(to: Prompt(userMessage), options: options)

            for try await partial in responseStream {
                // Abort if the chat was cleared or refreshed mid-stream
                guard activeSessionGeneration == generation else { return }
                streamingResponseText = partial.content
            }
        } else {
            _ = try await session.respond(to: Prompt(userMessage), options: options)
        }
    }

    @MainActor
    func dismissError() {
        showError = false
        errorMessage = nil
    }
}