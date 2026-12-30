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
        Self.resolveInstructions(baseInstructions: baseInstructions, defaults: defaults)
    }

    private static func resolveInstructions(baseInstructions: String, defaults: UserDefaults) -> String {
        var fullInstructions = ""

        // Only use base instructions if enabled
        let useBaseInstructions = defaults.object(forKey: "useBaseInstructions") as? Bool ?? true
        if useBaseInstructions {
            fullInstructions = baseInstructions
        }

        // Add custom instructions if enabled
        if defaults.bool(forKey: "useCustomInstructions") {
            if let customInstructions = defaults.string(forKey: "customInstructions"), !customInstructions.isEmpty {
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

    private(set) var session: any ModelSession

    /// The chat on screen. It is saved once it has an answer.
    private(set) var chatID = UUID()

    /// Nil until the chat has been saved.
    var savedChat: StoredChat? {
        library.chat(chatID)
    }

    var chatTitle: String? {
        savedChat?.title
    }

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

    /// The message being answered.
    private struct ActiveSend {
        let content: String
        /// The session's transcript just before the message went to it.
        var entriesBefore: [Transcript.Entry]
        let task: Task<Void, Never>
        let continuation: CheckedContinuation<Bool, Never>
    }

    @ObservationIgnored private var activeSend: ActiveSend?

    /// The chat as it was before its last turn was taken out to be answered again.
    private struct ReplacedTurn {
        let display: ConversationDisplay
        let session: any ModelSession
        let sessionCount: Int
        let responseID: Transcript.Entry.ID
        let rating: LanguageModelFeedback.Sentiment?
    }

    /// Set only while an answer is being regenerated.
    @ObservationIgnored private var replacedTurn: ReplacedTurn?

    // MARK: - Generation Options (read from UserDefaults / @AppStorage)

    /// Reads the current generation options from UserDefaults, matching keys set by GenerationOptionsView.
    private var generationOptions: GenerationOptions {
        let temperature = defaults.object(forKey: "temperature") as? Double ?? 0.7
        let maxResponseTokens = defaults.object(forKey: "maxTokens") as? Int ?? 2048

        return GenerationOptions(
            temperature: generationLimits.temperature(temperature),
            maximumResponseTokens: generationLimits.responseLength(maxResponseTokens)
        )
    }

    /// Whether to stream responses (set in GenerationOptionsView).
    private var streamResponses: Bool {
        return defaults.object(forKey: "streamResponses") as? Bool ?? true
    }

    /// Whether to auto-summarize when context window is exceeded (set in GenerationOptionsView).
    private var autoSummarize: Bool {
        return defaults.object(forKey: "autoSummarize") as? Bool ?? true
    }

    /// Context window size for sliding window logic (set in GenerationOptionsView).
    private var contextWindowSize: Int {
        let value = defaults.integer(forKey: "contextWindowSize")
        return generationLimits.contextWindow(value > 0 ? value : GenerationLimits.defaultContextWindow)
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

    /// Every saved chat, shared with the other windows.
    @ObservationIgnored let library: ChatLibrary
    @ObservationIgnored private let service: any ModelService
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let announce: (ChatAnnouncement) -> Void
    @ObservationIgnored private var hasAttemptedRestore = false

    // MARK: - Initialization

    /// Starts from `transcript` when there is one, and otherwise with an empty chat.
    init(
        service: any ModelService = LiveModelService(),
        transcript: Transcript? = nil,
        library: ChatLibrary = ChatLibrary(),
        defaults: UserDefaults = .standard,
        announce: @escaping (ChatAnnouncement) -> Void = { $0.post() }
    ) {
        self.service = service
        self.library = library
        self.defaults = defaults
        self.announce = announce
        self.session = if let transcript {
            service.makeSession(transcript: transcript)
        } else {
            service.makeSession(instructions: Self.resolveInstructions(
                baseInstructions: AppConfig.assistantInstructions,
                defaults: defaults
            ))
        }
    }

    /// What the model accepts, whatever the settings say.
    var generationLimits: GenerationLimits {
        GenerationLimits(contextSize: service.contextSize)
    }

    /// Whether the model can answer right now.
    var availability: SystemLanguageModel.Availability {
        service.availability
    }

    // MARK: - Persistence

    /// Brings back the chat that was open last. Only the first call does
    /// anything. A window opened while another has that chat starts empty.
    @MainActor
    func restoreSavedConversation() {
        guard !hasAttemptedRestore else { return }
        hasAttemptedRestore = true

        // A chat that already has messages (a UI test seed) wins over the saved one
        if hasConversationHistory {
            persistConversation()
        } else if let chat = library.restoreLastChat(for: self) {
            show(chat)
        } else {
            _ = library.claim(chatID, for: self)
        }
    }

    /// Shows all of a saved chat, but gives the model only the turns that fit its context.
    @MainActor
    private func show(_ chat: StoredChat) {
        chatID = chat.id
        let savedEntries = chat.messages.map(\.entry)
        archiveConversationForDisplay(from: savedEntries)
        session = makeSession(continuing: savedEntries)
    }

    /// A session with the current instructions and the recent turns of `entries` that fit its context.
    @MainActor
    private func makeSession(continuing entries: [Transcript.Entry]) -> any ModelSession {
        let currentInstructions = instructions
        var sessionEntries: [Transcript.Entry] = []
        if !currentInstructions.isEmpty {
            sessionEntries.append(.instructions(Transcript.Instructions(
                id: UUID().uuidString,
                segments: [.text(Transcript.TextSegment(content: currentInstructions))],
                toolDefinitions: []
            )))
        }
        sessionEntries += ConversationDisplay.recentTurns(in: entries, tokenBudget: historyTokenBudget)
        return service.makeSession(transcript: Transcript(entries: sessionEntries))
    }

    /// Saves the chat up to its last response. An unanswered prompt alone is not
    /// worth restoring.
    @MainActor
    func persistConversation() {
        library.save(ConversationDisplay.answeredEntries(in: displayedEntries), as: chatID, for: self)
    }

    // MARK: - Switching chats

    /// Leaves the current chat, which stays saved, for an empty one.
    @MainActor
    func startNewChat() {
        leaveChat()
        showEmptyChat()
        library.setOpenChat(nil)
    }

    /// Returns false if the chat is gone or another window has it open.
    @MainActor
    @discardableResult
    func openChat(_ id: UUID) -> Bool {
        guard id != chatID else { return true }
        guard let chat = library.chat(id), !library.isOpenElsewhere(id, for: self) else { return false }
        leaveChat()
        showEmptyChat()
        library.releaseClaims(of: self)
        _ = library.claim(id, for: self)
        show(chat)
        library.setOpenChat(id)
        return true
    }

    /// Deletes a chat for good. Deleting the one on screen leaves an empty chat.
    /// Returns false if another window has it open or it could not be deleted.
    @MainActor
    @discardableResult
    func deleteChat(_ id: UUID) -> Bool {
        guard library.delete(id, for: self) else { return false }
        if id == chatID {
            abandonGeneration()
            showEmptyChat()
            library.setOpenChat(nil)
        }
        return true
    }

    /// Ends any answer in progress and saves what has arrived in the chat it
    /// belongs to. The message never goes back to the composer, which by then
    /// belongs to another chat. An answer being regenerated comes back if
    /// nothing has arrived to replace it.
    @MainActor
    private func leaveChat() {
        if activeSend != nil, !keepPartialAnswer() {
            restoreReplacedTurn()
        }
        abandonGeneration()
        persistConversation()
    }

    @MainActor
    private func showEmptyChat() {
        chatID = UUID()
        library.releaseClaims(of: self)
        _ = library.claim(chatID, for: self)
        sessionCount = 1
        feedbackState.removeAll()
        dismissError()
        conversationDisplay.clear()
        session = service.makeSession(instructions: instructions)
    }

    // MARK: - Public Methods

    /// Whether a message is being answered, including any work done first to
    /// make room for it. `stopGenerating()` ends all of it.
    var isGenerating: Bool {
        isLoading || isSummarizing || isApplyingWindow
    }

    /// Sends a message and waits until it is answered, stopped or failed.
    ///
    /// Returns false when the message was not answered and the caller should give
    /// the text back. Sends superseded by leaving or deleting the chat return
    /// true because their text is no longer wanted.
    @MainActor
    @discardableResult
    func sendMessage(_ content: String) async -> Bool {
        guard !isGenerating, !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }

        if case .unavailable(let reason) = availability {
            errorMessage = ModelUnavailabilityReason(reason).descriptionText
            showError = true
            return false
        }

        return await answer(content)
    }

    /// Does the work of `sendMessage`, once it is clear that the message can be sent.
    @MainActor
    private func answer(_ content: String) async -> Bool {
        let generation = activeSessionGeneration
        isLoading = true
        streamingResponseText = nil

        // Resumed by `finishSend`, which stopping calls without waiting for the model to notice.
        return await withCheckedContinuation { continuation in
            let task = Task {
                let isHandled = await generateResponse(to: content, generation: generation)
                // Stopping, leaving or deleting the chat has finished this send already
                guard activeSessionGeneration == generation else { return }
                if !isHandled { restoreReplacedTurn() }
                persistConversation()
                finishSend(isHandled: isHandled)
                announce(isHandled ? .finished : .failed)
            }
            activeSend = ActiveSend(
                content: content,
                entriesBefore: Array(session.transcript),
                task: task,
                continuation: continuation
            )
        }
    }

    /// The last turn on screen, if it can be answered again right now.
    private var regenerableTurn: (prompt: Transcript.Entry, text: String, responseID: Transcript.Entry.ID)? {
        guard !isGenerating, case .available = availability,
              let turn = conversationDisplay.lastTurn(with: session.transcript),
              let text = StoredMessage(entry: turn.prompt)?.text,
              text.contains(where: { !$0.isWhitespace }) else { return nil }
        return (turn.prompt, text, turn.response.id)
    }

    /// The answer that `regenerateLastAnswer()` would replace. Nil while a
    /// message is being answered, without a last answer, or without a model.
    var regenerableResponseID: Transcript.Entry.ID? {
        regenerableTurn?.responseID
    }

    /// Answers the last message again, in place of the answer it has. The model
    /// does not see the old answer.
    ///
    /// Returns false when nothing could be regenerated, or when the attempt was
    /// stopped or failed without a new answer. The old answer and its rating are
    /// then back. As with `sendMessage`, leaving the chat returns true.
    @MainActor
    @discardableResult
    func regenerateLastAnswer() async -> Bool {
        guard let turn = regenerableTurn else { return false }
        replacedTurn = ReplacedTurn(
            display: conversationDisplay,
            session: session,
            sessionCount: sessionCount,
            responseID: turn.responseID,
            rating: feedbackState[turn.responseID]
        )

        feedbackState[turn.responseID] = nil
        conversationDisplay.remove(ids: [turn.prompt.id, turn.responseID])
        var entries = Array(session.transcript)
        if let start = entries.firstIndex(where: { $0.id == turn.prompt.id }) {
            entries.removeSubrange(start...)
            session = service.makeSession(transcript: Transcript(entries: entries))
        } else {
            // Room was made after this turn, so the session's instructions can quote it
            session = makeSession(continuing: conversationDisplay.archivedEntries)
        }

        return await answer(turn.text)
    }

    /// Brings back the turn being regenerated when nothing has replaced it.
    /// Comes before saving, so that the saved chat never loses the turn.
    @MainActor
    private func restoreReplacedTurn() {
        guard let replacedTurn else { return }
        conversationDisplay = replacedTurn.display
        session = replacedTurn.session
        sessionCount = replacedTurn.sessionCount
        feedbackState[replacedTurn.responseID] = replacedTurn.rating
        self.replacedTurn = nil
    }

    /// Ends the answer in progress. Text that has already arrived becomes the
    /// answer; without any, the message goes back to whoever sent it.
    @MainActor
    func stopGenerating() {
        guard activeSend != nil else { return }
        let isAnswered = keepPartialAnswer()
        invalidateGeneration()
        if !isAnswered { restoreReplacedTurn() }
        persistConversation()
        finishSend(isHandled: isAnswered)
        announce(.stopped)
    }

    /// Replaces the session with one that holds what is on screen: the entries
    /// from before the send, then the message and as much of its answer as
    /// arrived. The session's own transcript is not used because systems differ
    /// in what a cancelled answer leaves there. Returns false if there was no text.
    @MainActor
    private func keepPartialAnswer() -> Bool {
        guard let activeSend else { return false }
        let earlierIDs = Set(activeSend.entriesBefore.map(\.id))
        // The answer may have landed in the transcript just before the stop
        let landedAnswer = session.transcript
            .last { !earlierIDs.contains($0.id) && ConversationDisplay.isResponse($0) }
            .flatMap { StoredMessage(entry: $0)?.text }

        var entries = activeSend.entriesBefore
        // Either one can be ahead of the other when the answer is nearly complete
        let answer = [streamingResponseText, landedAnswer].compactMap(\.self).max { $0.count < $1.count }
        let hasAnswer = answer?.isEmpty == false
        if let answer, hasAnswer {
            entries += [
                StoredMessage(id: UUID().uuidString, role: .user, text: activeSend.content).entry,
                StoredMessage(id: UUID().uuidString, role: .assistant, text: answer).entry
            ]
        }
        session = service.makeSession(transcript: Transcript(entries: entries))
        return hasAnswer
    }

    /// Makes anything still running for the current session unable to change the chat.
    @MainActor
    private func invalidateGeneration() {
        activeSessionGeneration &+= 1
        activeSend?.task.cancel()
        isLoading = false
        isSummarizing = false
        isApplyingWindow = false
        streamingResponseText = nil
    }

    /// Drops the answer in progress along with the chat it belongs to.
    @MainActor
    private func abandonGeneration() {
        invalidateGeneration()
        finishSend(isHandled: true)
    }

    @MainActor
    private func finishSend(isHandled: Bool) {
        isLoading = false
        streamingResponseText = nil
        let continuation = activeSend?.continuation
        activeSend = nil
        replacedTurn = nil
        continuation?.resume(returning: isHandled)
    }

    /// Returns false only when generation failed, matching `sendMessage`.
    @MainActor
    private func generateResponse(to content: String, generation: UInt64) async -> Bool {
        // Stopped, left or deleted before this first ran
        guard activeSessionGeneration == generation else { return true }
        do {
            // Check if we need to apply sliding window BEFORE sending
            if shouldApplyWindow() {
                await applySlidingWindow(for: generation)
            }

            try await respond(to: content, generation: generation)
            return true
        } catch is CancellationError {
            guard activeSessionGeneration == generation else { return true }
            discardUnansweredPrompts()
            return false
        } catch ModelError.contextWindowExceeded {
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

        session.rate(sentiment)
    }

    @MainActor
    func getFeedback(for entryID: Transcript.Entry.ID) -> LanguageModelFeedback.Sentiment? {
        return feedbackState[entryID]
    }

    /// Starts a new chat with other base instructions. The current chat stays saved.
    @MainActor
    func updateInstructions(_ newInstructions: String) {
        baseInstructions = newInstructions
        startNewChat()
    }

    /// Stays true while the only turn of a chat is taken out to be answered again.
    var hasConversationHistory: Bool {
        replacedTurn != nil || !displayedEntries.isEmpty
    }

    @MainActor
    @discardableResult
    func applyInstructionsIfEmpty() -> Bool {
        guard !hasConversationHistory else { return false }
        abandonGeneration()
        session = service.makeSession(instructions: instructions)
        return true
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
        session = service.makeSession(transcript: Transcript(entries: entries))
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
            session = service.makeSession(instructions: instructions)
        } else {
            let contextInstructions = """
            \(instructions)

            You are continuing a conversation with the user. Here is the recent conversation history you should remember and continue from:

            RECENT CONVERSATION HISTORY:
            \(conversationHistory)

            Continue the conversation naturally, maintaining context from the history above.
            """
            session = service.makeSession(instructions: contextInstructions)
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
                session = service.makeSession(instructions: instructions)
                sessionCount += 1
            }

            try await respond(to: userMessage, generation: generation)
            return true
        } catch is CancellationError {
            guard activeSessionGeneration == generation else { return true }
            discardUnansweredPrompts()
            return false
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
        let conversationText = createConversationText(from: entries)
        let summaryPrompt = """
      Please summarize the following entire conversation comprehensively. Include all key points, topics discussed, user preferences, and important context that would help continue the conversation naturally:

      \(conversationText)
      """

        return try await service.generate(
            ConversationSummary.self,
            from: summaryPrompt,
            instructions: "You are an expert at summarizing conversations. Create comprehensive summaries that preserve all important context and details."
        )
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
        session = service.makeSession(instructions: contextInstructions)
        sessionCount += 1
    }

    @MainActor
    private func respond(to userMessage: String, generation: UInt64) async throws {
        guard activeSessionGeneration == generation else { return }
        let options = generationOptions
        // Making room for the message may have replaced the session
        activeSend?.entriesBefore = Array(session.transcript)
        streamingResponseText = nil

        if streamResponses {
            try await session.streamResponse(to: userMessage, options: options) { partial in
                // Ignore text that arrives after the chat was stopped, left or deleted
                guard activeSessionGeneration == generation else { return }
                streamingResponseText = partial
            }
        } else {
            _ = try await session.respond(to: userMessage, options: options)
        }
    }

    @MainActor
    func dismissError() {
        showError = false
        errorMessage = nil
    }
}

extension ChatViewModel: ChatOwner {
    func openChatWasDeleted() {
        abandonGeneration()
        showEmptyChat()
    }
}
