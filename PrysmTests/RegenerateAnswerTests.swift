//
//  RegenerateAnswerTests.swift
//  PrysmTests
//
//  Testing how the last answer is replaced, with only the model scripted
//

import Testing
import Foundation
import FoundationModels
@testable import Prysm

// ScriptedModelService only exists in Debug builds.
#if DEBUG
@MainActor
struct RegenerateAnswerTests {

    // MARK: - Helpers

    /// Settings of its own, so tests running in parallel cannot change them.
    private func makeDefaults(_ values: [String: Any] = [:]) -> UserDefaults {
        let defaults = UserDefaults(suiteName: "PrysmTests.RegenerateAnswer.\(UUID().uuidString)")!
        for (key, value) in values {
            defaults.set(value, forKey: key)
        }
        return defaults
    }

    private func makeStore() -> ConversationStore {
        ConversationStore(directory: FileManager.default.temporaryDirectory
            .appendingPathComponent("PrysmTests.RegenerateAnswer.\(UUID().uuidString)", isDirectory: true))
    }

    private func remove(_ store: ConversationStore) {
        try? FileManager.default.removeItem(at: store.directory)
    }

    /// `count` answered turns of about `tokens` tokens each.
    private func transcript(turns count: Int, tokens: Int = 20) -> Transcript {
        Transcript(entries: (0..<count).flatMap { index -> [Transcript.Entry] in
            [
                .prompt(Transcript.Prompt(
                    id: "p\(index)",
                    segments: [.text(Transcript.TextSegment(content: "Question \(index)"))]
                )),
                .response(Transcript.Response(
                    id: "r\(index)",
                    assetIDs: [],
                    segments: [.text(Transcript.TextSegment(content: String(repeating: "a", count: tokens * 4)))]
                ))
            ]
        })
    }

    private func messages(_ entries: [Transcript.Entry]) -> [String] {
        entries.compactMap { StoredMessage(entry: $0) }.map { "\($0.role.rawValue): \($0.text)" }
    }

    private func messages(_ viewModel: ChatViewModel) -> [String] {
        messages(viewModel.displayedEntries)
    }

    private func ids(_ viewModel: ChatViewModel) -> [Transcript.Entry.ID] {
        viewModel.displayedEntries.map(\.id)
    }

    /// Everything a session tells the model, including its instructions.
    private func contextText(_ transcript: Transcript) -> String {
        transcript.map { entry in
            guard case .instructions(let instructions) = entry else {
                return StoredMessage(entry: entry)?.text ?? ""
            }
            return instructions.segments.map { segment in
                if case .text(let text) = segment { return text.content }
                return ""
            }.joined(separator: " ")
        }.joined(separator: "\n")
    }

    private func reply(to prompt: String, earlierMessages: Int) -> String {
        "You asked: “\(prompt)”. Earlier messages: \(earlierMessages)."
    }

    /// A chat with two answered messages, "Hello" and "Again".
    private func makeAnsweredChat(
        _ service: ScriptedModelService,
        store: ConversationStore,
        defaults: UserDefaults? = nil
    ) async -> ChatViewModel {
        let viewModel = ChatViewModel(
            service: service,
            library: ChatLibrary(store: store),
            defaults: defaults ?? makeDefaults()
        )
        #expect(await viewModel.sendMessage("Hello"))
        #expect(await viewModel.sendMessage("Again"))
        return viewModel
    }

    /// Lets the main actor run other work until `condition` holds.
    private func wait(
        for condition: () -> Bool,
        sourceLocation: SourceLocation = #_sourceLocation
    ) async {
        let deadline = ContinuousClock.now + .seconds(10)
        while !condition() {
            guard ContinuousClock.now < deadline else {
                Issue.record("Timed out", sourceLocation: sourceLocation)
                return
            }
            try? await Task.sleep(for: .milliseconds(2))
        }
    }

    /// Starts regenerating and waits until `text` has streamed in, or until the model has the message.
    private func startRegenerating(
        _ viewModel: ChatViewModel,
        service: ScriptedModelService,
        until text: String? = nil
    ) async -> Task<Bool, Never> {
        let requestCount = service.requests.count
        let regeneration = Task { await viewModel.regenerateLastAnswer() }
        await wait {
            if let text { return viewModel.streamingResponseText == text }
            return service.requests.count > requestCount
        }
        return regeneration
    }

    // MARK: - A new answer

    @Test("Regenerating replaces the last turn on screen, in the context and on disk", arguments: [true, false])
    func testReplacesLastTurn(streams: Bool) async throws {
        let store = makeStore()
        defer { remove(store) }
        let service = ScriptedModelService()
        let viewModel = await makeAnsweredChat(
            service, store: store, defaults: makeDefaults(["streamResponses": streams])
        )
        let before = ids(viewModel)
        let messagesBefore = messages(viewModel)
        let oldAnswer = try #require(viewModel.regenerableResponseID)
        #expect(oldAnswer == before.last)

        #expect(await viewModel.regenerateLastAnswer())

        // The reply counts the earlier messages it was given, so an old turn left behind would change it.
        #expect(messagesBefore.last == "assistant: \(reply(to: "Again", earlierMessages: 2))")
        #expect(messages(viewModel) == messagesBefore)
        #expect(ids(viewModel).prefix(2) == before.prefix(2))
        #expect(Set(ids(viewModel)).isDisjoint(with: before.suffix(2)))
        #expect(service.requests.map(\.prompt) == ["Hello", "Again", "Again"])
        #expect(viewModel.regenerableResponseID == ids(viewModel).last)
        #expect(!viewModel.isGenerating)
        #expect(!viewModel.showError)

        let chats = store.loadAllChats()
        #expect(chats.count == 1)
        #expect(chats.first?.messages.map(\.id) == ids(viewModel))

        // The new answer is context for the next message, like any other.
        #expect(await viewModel.sendMessage("Next"))
        #expect(messages(viewModel).last == "assistant: \(reply(to: "Next", earlierMessages: 4))")
    }

    @Test("The rating goes with the answer it was given to")
    func testClearsRating() async throws {
        let store = makeStore()
        defer { remove(store) }
        let viewModel = await makeAnsweredChat(ScriptedModelService(), store: store)
        let firstAnswer = ids(viewModel)[1]
        let oldAnswer = try #require(viewModel.regenerableResponseID)
        viewModel.submitFeedback(for: firstAnswer, sentiment: .positive)
        viewModel.submitFeedback(for: oldAnswer, sentiment: .negative)

        #expect(await viewModel.regenerateLastAnswer())

        let newAnswer = try #require(viewModel.regenerableResponseID)
        #expect(viewModel.getFeedback(for: oldAnswer) == nil)
        #expect(viewModel.getFeedback(for: newAnswer) == nil)
        #expect(viewModel.getFeedback(for: firstAnswer) == .positive)
    }

    @Test("An answer restored from disk can be regenerated")
    func testRegeneratesRestoredChat() async throws {
        let store = makeStore()
        defer { remove(store) }
        let before = ids(await makeAnsweredChat(ScriptedModelService(), store: store))

        let relaunched = ChatViewModel(
            service: ScriptedModelService(),
            library: ChatLibrary(store: store),
            defaults: makeDefaults()
        )
        relaunched.restoreSavedConversation()
        #expect(relaunched.regenerableResponseID == before.last)

        #expect(await relaunched.regenerateLastAnswer())

        #expect(messages(relaunched).suffix(2) == [
            "user: Again", "assistant: \(reply(to: "Again", earlierMessages: 2))"
        ])
        #expect(ids(relaunched).count == 4)
        #expect(ids(relaunched).last != before.last)
        #expect(store.loadAllChats().map { $0.messages.map(\.id) } == [ids(relaunched)])
    }

    @Test("An overflow while regenerating is recovered without repeating the message")
    func testOverflowRecovers() async {
        let service = ScriptedModelService(.overflowOnce)
        let viewModel = ChatViewModel(service: service, transcript: transcript(turns: 2), defaults: makeDefaults())

        #expect(await viewModel.regenerateLastAnswer())

        #expect(ids(viewModel).prefix(2) == ["p0", "r0"])
        #expect(messages(viewModel).suffix(2) == [
            "user: Question 1", "assistant: \(reply(to: "Question 1", earlierMessages: 0))"
        ])
        #expect(viewModel.displayedEntries.count == 4)
        #expect(!viewModel.showError)
    }

    @Test("A session whose instructions quote the old turn is not used to answer it again")
    func testDropsQuotedTurn() async throws {
        let service = ScriptedModelService(.failOnce)
        let viewModel = ChatViewModel(
            service: service,
            transcript: transcript(turns: 8, tokens: 100),
            defaults: makeDefaults(["contextWindowSize": 1024])
        )
        // Trims the chat, which moves the recent turns into the instructions, and then fails.
        #expect(!(await viewModel.sendMessage("Hello")))
        #expect(contextText(viewModel.session.transcript).contains("Question 7"))
        #expect(viewModel.regenerableResponseID == "r7")

        #expect(await viewModel.regenerateLastAnswer())

        let request = try #require(service.requests.last)
        #expect(request.prompt == "Question 7")
        #expect(!contextText(request.transcript).contains("Question 7"))
        #expect(contextText(request.transcript).contains("Question 6"))
        #expect(Array(ids(viewModel).prefix(14)) == (0..<7).flatMap { ["p\($0)", "r\($0)"] })
        #expect(viewModel.displayedEntries.count == 16)
        #expect(!ids(viewModel).contains("r7"))
    }

    // MARK: - No new answer

    @Test("A failure brings back the old answer, its rating and the saved chat", arguments: [true, false])
    func testFailureRestoresAnswer(keepsFailedPrompts: Bool) async throws {
        let store = makeStore()
        defer { remove(store) }
        let service = ScriptedModelService()
        service.keepsFailedPrompts = keepsFailedPrompts
        let viewModel = await makeAnsweredChat(service, store: store)
        let before = ids(viewModel)
        let savedBefore = store.loadAllChats()
        let answer = try #require(viewModel.regenerableResponseID)
        viewModel.submitFeedback(for: answer, sentiment: .negative)
        service.script = .failOnce

        #expect(!(await viewModel.regenerateLastAnswer()))

        #expect(viewModel.showError)
        #expect(!viewModel.isGenerating)
        #expect(ids(viewModel) == before)
        #expect(viewModel.getFeedback(for: answer) == .negative)
        #expect(store.loadAllChats() == savedBefore)

        viewModel.dismissError()
        #expect(await viewModel.regenerateLastAnswer())
        #expect(messages(viewModel).last == "assistant: \(reply(to: "Again", earlierMessages: 2))")
        #expect(viewModel.displayedEntries.count == 4)
        #expect(ids(viewModel).last != answer)
    }

    @Test("Stopping before any text brings back the old answer and its rating")
    func testStopWithoutTextRestoresAnswer() async {
        let store = makeStore()
        defer { remove(store) }
        let service = ScriptedModelService()
        let viewModel = await makeAnsweredChat(service, store: store)
        let before = ids(viewModel)
        viewModel.submitFeedback(for: before[3], sentiment: .positive)
        let savedBefore = store.loadAllChats()
        service.script = .silent
        let regeneration = await startRegenerating(viewModel, service: service)
        #expect(!ids(viewModel).contains(before[3]), "The old answer should leave the screen")
        #expect(viewModel.getFeedback(for: before[3]) == nil, "The rating should leave with the answer")
        #expect(store.loadAllChats() == savedBefore, "The saved chat should keep the old answer until there is a new one")

        viewModel.stopGenerating()

        #expect(!(await regeneration.value))
        #expect(ids(viewModel) == before)
        #expect(viewModel.getFeedback(for: before[3]) == .positive)
        #expect(viewModel.regenerableResponseID == before.last)
        #expect(store.loadAllChats() == savedBefore)
        #expect(!viewModel.showError)

        service.script = .reply
        #expect(await viewModel.sendMessage("Next"))
        #expect(messages(viewModel).last == "assistant: \(reply(to: "Next", earlierMessages: 4))")
    }

    @Test("Stopping keeps the text that arrived as the new answer")
    func testStopKeepsPartialAnswer() async {
        let store = makeStore()
        defer { remove(store) }
        let service = ScriptedModelService()
        let viewModel = await makeAnsweredChat(service, store: store)
        let before = ids(viewModel)
        viewModel.submitFeedback(for: before[3], sentiment: .positive)
        service.script = .hold
        let partial = "You asked: “Again”. Earlier messages:"
        let regeneration = await startRegenerating(viewModel, service: service, until: partial)

        viewModel.stopGenerating()

        #expect(await regeneration.value)
        #expect(messages(viewModel) == [
            "user: Hello", "assistant: \(reply(to: "Hello", earlierMessages: 0))",
            "user: Again", "assistant: \(partial)"
        ])
        #expect(!ids(viewModel).contains(before[3]))
        #expect(viewModel.getFeedback(for: before[3]) == nil, "The old answer's rating should not come back")
        #expect(viewModel.regenerableResponseID == ids(viewModel).last, "The stopped answer can be regenerated in turn")
        #expect(store.loadAllChats().map { $0.messages.map(\.id) } == [ids(viewModel)])
    }

    @Test("Stopping while room is being made brings back the old answer")
    func testStopDuringSummaryRestoresAnswer() async {
        let service = ScriptedModelService(.overflowOnce)
        service.holdsSummaries = true
        let viewModel = ChatViewModel(service: service, transcript: transcript(turns: 2), defaults: makeDefaults())
        let session = viewModel.session
        let regeneration = Task { await viewModel.regenerateLastAnswer() }
        await wait { viewModel.isSummarizing && service.summaryCount == 1 }

        viewModel.stopGenerating()

        #expect(!(await regeneration.value))
        #expect(ids(viewModel) == ["p0", "r0", "p1", "r1"])
        #expect(viewModel.session === session)
        #expect(viewModel.sessionCount == 1)
    }

    // MARK: - Leaving the chat

    @Test("Opening another chat before any text keeps the old answer in the first one")
    func testSwitchBeforeTextKeepsAnswer() async throws {
        let store = makeStore()
        defer { remove(store) }
        let service = ScriptedModelService()
        let viewModel = await makeAnsweredChat(service, store: store)
        let first = viewModel.chatID
        let before = ids(viewModel)
        viewModel.startNewChat()
        #expect(await viewModel.sendMessage("Other"))
        let other = viewModel.chatID
        let otherMessages = ids(viewModel)
        #expect(viewModel.openChat(first))
        service.script = .silent
        let regeneration = await startRegenerating(viewModel, service: service)

        #expect(viewModel.openChat(other))

        #expect(await regeneration.value, "Leaving is not a failure")
        #expect(ids(viewModel) == otherMessages)
        let savedFirst = try #require(store.loadChat(first))
        #expect(savedFirst.messages.map(\.id) == before)
        #expect(viewModel.openChat(first))
        #expect(ids(viewModel) == before)
        #expect(viewModel.regenerableResponseID == before.last)
    }

    @Test("Opening another chat after some text keeps that text as the answer")
    func testSwitchAfterTextKeepsPartialAnswer() async throws {
        let store = makeStore()
        defer { remove(store) }
        let service = ScriptedModelService()
        let viewModel = await makeAnsweredChat(service, store: store)
        let first = viewModel.chatID
        service.script = .hold
        let partial = "You asked: “Again”. Earlier messages:"
        let regeneration = await startRegenerating(viewModel, service: service, until: partial)

        viewModel.startNewChat()

        #expect(await regeneration.value)
        let savedChat = try #require(store.loadChat(first))
        let saved = savedChat.messages.map(\.entry)
        #expect(messages(saved).suffix(2) == ["user: Again", "assistant: \(partial)"])
        #expect(saved.count == 4)
        #expect(!viewModel.hasConversationHistory)
    }

    @Test("Deleting the chat while regenerating leaves nothing")
    func testDeleteWhileRegenerating() async {
        let store = makeStore()
        defer { remove(store) }
        let service = ScriptedModelService()
        let viewModel = await makeAnsweredChat(service, store: store)
        service.script = .silent
        let regeneration = await startRegenerating(viewModel, service: service)

        #expect(viewModel.deleteChat(viewModel.chatID))

        #expect(await regeneration.value)
        #expect(!viewModel.hasConversationHistory)
        #expect(viewModel.regenerableResponseID == nil)
        #expect(store.loadAllChats().isEmpty)
    }

    @Test("A chat whose only turn is being regenerated does not count as empty")
    func testOnlyTurnIsNotTreatedAsEmpty() async {
        let viewModel = ChatViewModel(
            service: ScriptedModelService(),
            transcript: transcript(turns: 1),
            defaults: makeDefaults()
        )

        // Queued in this order, so the check runs before the prompt is back in the session.
        let regeneration = Task { await viewModel.regenerateLastAnswer() }
        let check = Task {
            #expect(viewModel.isGenerating)
            #expect(viewModel.hasConversationHistory)
            #expect(!viewModel.applyInstructionsIfEmpty())
        }
        await check.value

        #expect(await regeneration.value)
        #expect(messages(viewModel) == [
            "user: Question 0", "assistant: \(reply(to: "Question 0", earlierMessages: 0))"
        ])
    }

    // MARK: - When it is offered

    @Test("Without a last answer there is nothing to regenerate")
    func testNothingToRegenerate() async {
        let service = ScriptedModelService()
        let empty = ChatViewModel(service: service, defaults: makeDefaults())
        let unanswered = ChatViewModel(
            service: service,
            transcript: Transcript(entries: Array(transcript(turns: 2).dropLast())),
            defaults: makeDefaults()
        )

        for viewModel in [empty, unanswered] {
            let before = ids(viewModel)
            #expect(viewModel.regenerableResponseID == nil)
            #expect(!(await viewModel.regenerateLastAnswer()))
            #expect(ids(viewModel) == before)
        }
        #expect(service.requests.isEmpty)
    }

    @Test("Nothing can be regenerated while a message is being answered")
    func testNotWhileGenerating() async {
        let service = ScriptedModelService(.silent)
        let viewModel = ChatViewModel(service: service, transcript: transcript(turns: 1), defaults: makeDefaults())
        #expect(viewModel.regenerableResponseID == "r0")
        let send = Task { await viewModel.sendMessage("Hello") }
        await wait { service.requests.count == 1 }

        #expect(viewModel.regenerableResponseID == nil)
        #expect(!(await viewModel.regenerateLastAnswer()))
        #expect(viewModel.isGenerating, "The message in progress should go on")
        #expect(service.requests.count == 1)

        viewModel.stopGenerating()
        #expect(!(await send.value))
        #expect(viewModel.regenerableResponseID == "r0")
    }

    @Test("Nothing can be regenerated without a model")
    func testNotWithoutModel() async {
        let service = ScriptedModelService(availability: .unavailable(.modelNotReady))
        let viewModel = ChatViewModel(service: service, transcript: transcript(turns: 1), defaults: makeDefaults())

        #expect(viewModel.regenerableResponseID == nil)
        #expect(!(await viewModel.regenerateLastAnswer()))
        #expect(ids(viewModel) == ["p0", "r0"])
        #expect(service.requests.isEmpty)
    }
}
#endif
