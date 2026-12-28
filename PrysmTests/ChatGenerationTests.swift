//
//  ChatGenerationTests.swift
//  PrysmTests
//
//  Testing how a message becomes an answer, with only the model scripted
//

import Testing
import Foundation
import FoundationModels
@testable import Prysm

// ScriptedModelService only exists in Debug builds.
#if DEBUG
@MainActor
struct ChatGenerationTests {

    // MARK: - Helpers

    /// Settings of its own, so tests running in parallel cannot change them.
    private func makeDefaults(_ values: [String: Any] = [:]) -> UserDefaults {
        let defaults = UserDefaults(suiteName: "PrysmTests.ChatGeneration.\(UUID().uuidString)")!
        for (key, value) in values {
            defaults.set(value, forKey: key)
        }
        return defaults
    }

    private func makeStore() -> ConversationStore {
        ConversationStore(directory: FileManager.default.temporaryDirectory
            .appendingPathComponent("PrysmTests.ChatGeneration.\(UUID().uuidString)", isDirectory: true))
    }

    private func remove(_ store: ConversationStore) {
        try? FileManager.default.removeItem(at: store.directory)
    }

    /// The messages of the only saved chat, read from disk.
    private func saved(in store: ConversationStore) -> [Transcript.Entry] {
        let chats = store.loadAllChats()
        #expect(chats.count <= 1)
        return chats.first?.messages.map(\.entry) ?? []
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

    private func reply(to prompt: String, earlierMessages: Int) -> String {
        "You asked: “\(prompt)”. Earlier messages: \(earlierMessages)."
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

    /// Holds the scripted model at a chosen chunk until the test lets it go on.
    private final class Gate {
        private var continuation: CheckedContinuation<Void, Never>?
        var isWaiting: Bool { continuation != nil }

        func wait() async {
            await withCheckedContinuation { continuation = $0 }
        }

        func open() {
            continuation?.resume()
            continuation = nil
        }
    }

    /// Makes `service` wait at `gate` after sending chunk `index` of its first answer.
    private func hold(_ service: ScriptedModelService, afterChunk index: Int, at gate: Gate) {
        var hasHeld = false
        service.onChunk = { position in
            guard position == index, !hasHeld else { return }
            hasHeld = true
            await gate.wait()
        }
    }

    // MARK: - Answers

    @Test("Each send adds one prompt and one response, and saves them", arguments: [true, false])
    func testSendAddsOneExchange(streams: Bool) async {
        let store = makeStore()
        defer { remove(store) }
        let viewModel = ChatViewModel(
            service: ScriptedModelService(),
            library: ChatLibrary(store: store),
            defaults: makeDefaults(["streamResponses": streams])
        )

        #expect(await viewModel.sendMessage("Hello"))
        #expect(messages(viewModel) == ["user: Hello", "assistant: \(reply(to: "Hello", earlierMessages: 0))"])

        #expect(await viewModel.sendMessage("Again"))
        #expect(messages(viewModel) == [
            "user: Hello", "assistant: \(reply(to: "Hello", earlierMessages: 0))",
            "user: Again", "assistant: \(reply(to: "Again", earlierMessages: 2))"
        ])

        #expect(messages(saved(in: store)) == messages(viewModel))
        #expect(!viewModel.isLoading)
        #expect(viewModel.streamingResponseText == nil)
        #expect(!viewModel.showError)
    }

    @Test("Nothing is saved until the answer is finished")
    func testSavesOnlyFinishedAnswers() async {
        let store = makeStore()
        defer { remove(store) }
        let service = ScriptedModelService()
        let gate = Gate()
        hold(service, afterChunk: 0, at: gate)
        let viewModel = ChatViewModel(service: service, library: ChatLibrary(store: store), defaults: makeDefaults())

        let send = Task { await viewModel.sendMessage("Hello") }
        await wait { gate.isWaiting }
        #expect(viewModel.streamingResponseText == "You asked:")
        #expect(viewModel.isLoading)
        #expect(saved(in: store).isEmpty)

        gate.open()
        #expect(await send.value)
        #expect(saved(in: store).count == 2)
    }

    // MARK: - Context window

    @Test("A chat near its limit gets a new session and keeps every message on screen")
    func testTrimmingKeepsMessages() async throws {
        let service = ScriptedModelService()
        // About 800 of 1024 tokens, which is over the three-quarter threshold.
        let history = transcript(turns: 8, tokens: 100)
        let viewModel = ChatViewModel(
            service: service,
            transcript: history,
            defaults: makeDefaults(["contextWindowSize": 1024])
        )
        let session = viewModel.session

        #expect(await viewModel.sendMessage("Hello"))

        #expect(viewModel.session !== session)
        #expect(viewModel.sessionCount == 2)
        #expect(viewModel.displayedEntries.prefix(16).map(\.id) == history.map(\.id))
        #expect(viewModel.displayedEntries.count == 18)

        let sent = try #require(service.requests.last).transcript
        #expect(sent.estimatedTokenCount < 768, "The prompt should go to a session with room for it")
        guard case .instructions(let instructions) = sent.first, case .text(let text) = instructions.segments.first else {
            Issue.record("Recent history should be in the new session's instructions")
            return
        }
        #expect(text.content.contains("Question 7"))
        #expect(!text.content.contains("Question 0"))
    }

    @Test("A short chat keeps its session")
    func testShortChatIsNotTrimmed() async {
        let viewModel = ChatViewModel(
            service: ScriptedModelService(),
            transcript: transcript(turns: 2),
            defaults: makeDefaults()
        )
        let session = viewModel.session

        #expect(await viewModel.sendMessage("Hello"))

        #expect(viewModel.session === session)
        #expect(viewModel.sessionCount == 1)
    }

    @Test("Settings beyond the model's limits are clamped in the request and when trimming")
    func testStoredSettingsAreClamped() async throws {
        let service = ScriptedModelService(contextSize: 4096)
        // About 3,600 tokens: over the threshold for 4,096 but far below the one for 16,384.
        let viewModel = ChatViewModel(
            service: service,
            transcript: transcript(turns: 9, tokens: 400),
            defaults: makeDefaults(["temperature": 1.6, "contextWindowSize": 16384, "maxTokens": 8192])
        )

        #expect(await viewModel.sendMessage("Hello"))

        let options = try #require(service.requests.last).options
        #expect(options.temperature == 1.0)
        #expect(options.maximumResponseTokens == 2048)
        #expect(viewModel.sessionCount == 2)
    }

    enum Recovery: CaseIterable {
        case summarized, withoutSummary, summaryFails
    }

    @Test("An overflow is recovered and every message stays", arguments: Recovery.allCases, [true, false])
    func testOverflowRecovers(recovery: Recovery, keepsFailedPrompts: Bool) async throws {
        let service = ScriptedModelService(.overflowOnce)
        service.keepsFailedPrompts = keepsFailedPrompts
        service.failsSummaries = recovery == .summaryFails
        let viewModel = ChatViewModel(
            service: service,
            transcript: transcript(turns: 2),
            defaults: makeDefaults(["autoSummarize": recovery != .withoutSummary])
        )

        #expect(await viewModel.sendMessage("Hello"))

        #expect(service.requests.map(\.prompt) == ["Hello", "Hello"])
        #expect(service.summaryCount == (recovery == .withoutSummary ? 0 : 1))
        #expect(messages(viewModel).suffix(2) == [
            "user: Hello", "assistant: \(reply(to: "Hello", earlierMessages: 0))"
        ])
        #expect(viewModel.displayedEntries.prefix(4).map(\.id) == ["p0", "r0", "p1", "r1"])
        #expect(viewModel.displayedEntries.count == 6)
        #expect(!viewModel.showError)
        #expect(!viewModel.isSummarizing)

        let retried = Array(try #require(service.requests.last).transcript)
        #expect(messages(retried).isEmpty, "The retry should start from a session without old messages")
        var instructions = ""
        if case .instructions(let entry) = retried.first, case .text(let text) = entry.segments.first {
            instructions = text.content
        }
        #expect(instructions.contains("Scripted summary") == (recovery == .summarized))
    }

    // MARK: - Errors

    @Test("An error gives the message back the same way whatever the session kept", arguments: [true, false])
    func testErrorGivesMessageBack(keepsFailedPrompts: Bool) async {
        let store = makeStore()
        defer { remove(store) }
        let service = ScriptedModelService(.failOnce)
        service.keepsFailedPrompts = keepsFailedPrompts
        let viewModel = ChatViewModel(
            service: service,
            transcript: transcript(turns: 1),
            library: ChatLibrary(store: store),
            defaults: makeDefaults()
        )

        #expect(!(await viewModel.sendMessage("Hello")))

        #expect(viewModel.showError)
        #expect(viewModel.errorMessage == FoundationModelsErrorHandler.message(for: .rateLimited))
        #expect(!viewModel.isLoading)
        #expect(viewModel.displayedEntries.map(\.id) == ["p0", "r0"])
        #expect(saved(in: store).map(\.id) == ["p0", "r0"])

        viewModel.dismissError()
        #expect(await viewModel.sendMessage("Hello"))
        #expect(messages(viewModel).suffix(2) == [
            "user: Hello", "assistant: \(reply(to: "Hello", earlierMessages: 2))"
        ])
        #expect(viewModel.displayedEntries.count == 4)
    }

    // MARK: - Stop

    /// Starts a send and waits until `text` has streamed in, or until the model has the message.
    private func startSending(
        _ content: String,
        to viewModel: ChatViewModel,
        service: ScriptedModelService,
        until text: String?
    ) async -> Task<Bool, Never> {
        let requestCount = service.requests.count
        let send = Task { await viewModel.sendMessage(content) }
        await wait {
            if let text { return viewModel.streamingResponseText == text }
            return service.requests.count > requestCount
        }
        return send
    }

    @Test("Stopping keeps exactly the text that arrived, also after a relaunch")
    func testStopKeepsPartialAnswer() async {
        let store = makeStore()
        defer { remove(store) }
        let service = ScriptedModelService(.hold)
        let viewModel = ChatViewModel(service: service, library: ChatLibrary(store: store), defaults: makeDefaults())
        let partial = "You asked: “Hello”. Earlier messages:"
        let send = await startSending("Hello", to: viewModel, service: service, until: partial)
        #expect(viewModel.isGenerating)

        viewModel.stopGenerating()

        #expect(!viewModel.isGenerating)
        #expect(viewModel.streamingResponseText == nil)
        #expect(messages(viewModel) == ["user: Hello", "assistant: \(partial)"])
        #expect(await send.value, "A partly answered message is not given back")
        #expect(messages(viewModel) == ["user: Hello", "assistant: \(partial)"])
        #expect(!viewModel.showError)

        let relaunched = ChatViewModel(
            service: service,
            library: ChatLibrary(store: store),
            defaults: makeDefaults()
        )
        relaunched.restoreSavedConversation()
        #expect(messages(relaunched) == messages(viewModel))

        // The stopped answer is context for the next message, like any other.
        service.script = .reply
        #expect(await viewModel.sendMessage("Next"))
        #expect(messages(viewModel).last == "assistant: \(reply(to: "Next", earlierMessages: 2))")
        #expect(viewModel.displayedEntries.count == 4)
    }

    @Test("Stopping before any text gives the message back and leaves no bubble", arguments: [true, false])
    func testStopWithoutText(streams: Bool) async {
        let store = makeStore()
        defer { remove(store) }
        // Without streaming, chunks that arrived were never shown, so they do not count.
        let service = ScriptedModelService(streams ? .silent : .hold)
        let viewModel = ChatViewModel(
            service: service,
            transcript: transcript(turns: 1),
            library: ChatLibrary(store: store),
            defaults: makeDefaults(["streamResponses": streams])
        )
        let send = await startSending("Hello", to: viewModel, service: service, until: nil)

        viewModel.stopGenerating()

        #expect(!(await send.value))
        #expect(viewModel.displayedEntries.map(\.id) == ["p0", "r0"])
        #expect(!viewModel.isGenerating)
        #expect(!viewModel.showError)

        service.script = .reply
        #expect(await viewModel.sendMessage("Hello"))
        #expect(messages(viewModel).last == "assistant: \(reply(to: "Hello", earlierMessages: 2))")
        #expect(viewModel.displayedEntries.count == 4)
    }

    @Test("Stopping during a summary keeps the whole chat and the next send works")
    func testStopDuringSummary() async {
        let service = ScriptedModelService(.overflowOnce)
        service.holdsSummaries = true
        let viewModel = ChatViewModel(
            service: service,
            transcript: transcript(turns: 2),
            defaults: makeDefaults()
        )
        let send = Task { await viewModel.sendMessage("Hello") }
        await wait { viewModel.isSummarizing && service.summaryCount == 1 }
        #expect(viewModel.isGenerating)

        viewModel.stopGenerating()

        #expect(!(await send.value))
        #expect(!viewModel.isGenerating)
        #expect(viewModel.displayedEntries.map(\.id) == ["p0", "r0", "p1", "r1"])

        #expect(await viewModel.sendMessage("Again"))
        #expect(viewModel.displayedEntries.count == 6)
        #expect(service.requests.map(\.prompt) == ["Hello", "Again"])
    }

    @Test("Stopping as the last chunk lands leaves one response", arguments: [true, false])
    func testStopAsAnswerLands(ignoresCancellation: Bool) async {
        let service = ScriptedModelService()
        service.ignoresCancellation = ignoresCancellation
        let gate = Gate()
        hold(service, afterChunk: 3, at: gate)
        let viewModel = ChatViewModel(service: service, defaults: makeDefaults())
        let answer = reply(to: "Hello", earlierMessages: 0)
        let send = Task { await viewModel.sendMessage("Hello") }
        await wait { gate.isWaiting }

        viewModel.stopGenerating()
        gate.open()

        #expect(await send.value)
        #expect(messages(viewModel) == ["user: Hello", "assistant: \(answer)"])
    }

    enum Interruption: CaseIterable {
        case stop, clear
    }

    @Test("Text that arrives after stopping or clearing changes nothing", arguments: Interruption.allCases)
    func testLateOutputIsIgnored(interruption: Interruption) async {
        let store = makeStore()
        defer { remove(store) }
        let service = ScriptedModelService()
        service.ignoresCancellation = true
        let gate = Gate()
        hold(service, afterChunk: 1, at: gate)
        var finishedAnswers = 0
        service.onAnswer = { finishedAnswers += 1 }
        let viewModel = ChatViewModel(service: service, library: ChatLibrary(store: store), defaults: makeDefaults())
        let first = Task { await viewModel.sendMessage("Hello") }
        await wait { gate.isWaiting }

        switch interruption {
        case .stop: viewModel.stopGenerating()
        case .clear: viewModel.deleteChat(viewModel.chatID)
        }
        #expect(await first.value)

        // The second answer is in progress when the rest of the first one arrives.
        let secondGate = Gate()
        hold(service, afterChunk: 1, at: secondGate)
        let second = Task { await viewModel.sendMessage("Next") }
        await wait { secondGate.isWaiting }
        gate.open()
        await wait { finishedAnswers == 1 }
        #expect(viewModel.streamingResponseText == "You asked: “Next”.")
        #expect(viewModel.isGenerating)
        secondGate.open()
        #expect(await second.value)

        let kept = interruption == .stop ? ["user: Hello", "assistant: You asked: “Hello”."] : []
        #expect(messages(viewModel) == kept + [
            "user: Next", "assistant: \(reply(to: "Next", earlierMessages: kept.count))"
        ])
        #expect(messages(saved(in: store)) == messages(viewModel))
    }

    @Test("Stopping keeps an answer the session finished before the chat noticed")
    func testStopAfterSessionFinished() async {
        let service = ScriptedModelService()
        let viewModel = ChatViewModel(service: service, defaults: makeDefaults(["streamResponses": false]))
        // Runs inside the session, after it stores the answer and before the chat hears of it.
        service.onAnswer = { viewModel.stopGenerating() }

        #expect(await viewModel.sendMessage("Hello"))

        #expect(messages(viewModel) == ["user: Hello", "assistant: \(reply(to: "Hello", earlierMessages: 0))"])
        #expect(!viewModel.isGenerating)
    }

    @Test("Stopping after a trim keeps the messages from before it")
    func testStopAfterTrim() async {
        let service = ScriptedModelService(.hold)
        let viewModel = ChatViewModel(
            service: service,
            transcript: transcript(turns: 8, tokens: 100),
            defaults: makeDefaults(["contextWindowSize": 1024])
        )
        let send = await startSending(
            "Hello", to: viewModel, service: service, until: "You asked: “Hello”. Earlier messages:"
        )
        #expect(viewModel.sessionCount == 2)

        viewModel.stopGenerating()

        #expect(await send.value)
        #expect(viewModel.displayedEntries.count == 18)
        #expect(Set(viewModel.displayedEntries.map(\.id)).count == 18)
    }

    @Test("Clearing the chat during an answer drops it")
    func testClearDuringAnswer() async {
        let store = makeStore()
        defer { remove(store) }
        let service = ScriptedModelService(.hold)
        let viewModel = ChatViewModel(service: service, library: ChatLibrary(store: store), defaults: makeDefaults())
        let send = await startSending(
            "Hello", to: viewModel, service: service, until: "You asked: “Hello”. Earlier messages:"
        )

        viewModel.deleteChat(viewModel.chatID)

        #expect(await send.value, "A cleared message is no longer wanted")
        #expect(!viewModel.isGenerating)
        #expect(!viewModel.hasConversationHistory)
        #expect(saved(in: store).isEmpty)
    }

    @Test("Leaving a chat during an answer keeps the partial answer there and nothing elsewhere")
    func testSwitchDuringAnswer() async throws {
        let store = makeStore()
        defer { remove(store) }
        let service = ScriptedModelService()
        service.ignoresCancellation = true
        let library = ChatLibrary(store: store)
        let viewModel = ChatViewModel(service: service, library: library, defaults: makeDefaults())
        #expect(await viewModel.sendMessage("In B"))
        let chatB = viewModel.chatID
        let messagesInB = messages(viewModel)
        viewModel.startNewChat()
        let chatA = viewModel.chatID
        let gate = Gate()
        hold(service, afterChunk: 1, at: gate)
        var hasFinished = false
        service.onAnswer = { hasFinished = true }
        let send = Task { await viewModel.sendMessage("In A") }
        await wait { gate.isWaiting }

        #expect(viewModel.openChat(chatB))

        #expect(await send.value, "The message must not go back to the composer")
        gate.open()
        await wait { hasFinished }
        #expect(messages(viewModel) == messagesInB)
        #expect(!viewModel.isGenerating)
        let savedA = try #require(store.loadChat(chatA))
        #expect(messages(savedA.messages.map(\.entry)) == ["user: In A", "assistant: You asked: “In A”."])
        #expect(messages(try #require(store.loadChat(chatB)).messages.map(\.entry)) == messagesInB)

        // The next answer knows the reopened chat's own messages.
        service.onAnswer = {}
        #expect(await viewModel.sendMessage("Next"))
        #expect(messages(viewModel).last == "assistant: \(reply(to: "Next", earlierMessages: 2))")
    }

    @Test("Leaving a chat before any text arrives keeps its earlier messages and drops the unanswered one")
    func testSwitchBeforeText() async {
        let store = makeStore()
        defer { remove(store) }
        let library = ChatLibrary(store: store)
        let first = ChatViewModel(service: ScriptedModelService(), library: library, defaults: makeDefaults())
        #expect(await first.sendMessage("Answered"))
        let chat = first.chatID
        let before = messages(first)
        first.startNewChat()
        let viewModel = ChatViewModel(service: ScriptedModelService(.silent), library: library, defaults: makeDefaults())
        #expect(viewModel.openChat(chat))
        let send = Task { await viewModel.sendMessage("Unanswered") }
        await wait { viewModel.isGenerating }

        viewModel.startNewChat()

        #expect(await send.value, "The message must not go back to the composer")
        #expect(viewModel.openChat(chat))
        #expect(messages(viewModel) == before)
        #expect(store.loadChat(chat)?.messages.count == before.count)
    }

    @Test("Deleting all chats during an answer leaves nothing, even when the answer ends later")
    func testDeleteAllDuringAnswer() async {
        let store = makeStore()
        defer { remove(store) }
        let service = ScriptedModelService()
        service.ignoresCancellation = true
        let gate = Gate()
        hold(service, afterChunk: 1, at: gate)
        var hasFinished = false
        service.onAnswer = { hasFinished = true }
        let library = ChatLibrary(store: store)
        let viewModel = ChatViewModel(service: service, library: library, defaults: makeDefaults())
        viewModel.restoreSavedConversation()
        let send = Task { await viewModel.sendMessage("Hello") }
        await wait { gate.isWaiting }

        library.deleteAll()

        #expect(await send.value)
        gate.open()
        await wait { hasFinished }
        #expect(!viewModel.hasConversationHistory)
        #expect(!viewModel.isGenerating)
        #expect(store.loadAllChats().isEmpty)
    }

    @Test("Stopping before a trim has begun does not block the next message")
    func testStopBeforeTrimStarts() async {
        let service = ScriptedModelService()
        let viewModel = ChatViewModel(
            service: service,
            transcript: transcript(turns: 8, tokens: 100),
            defaults: makeDefaults(["contextWindowSize": 1024])
        )

        // Queued in this order, so the stop runs before the work the send starts.
        let send = Task { await viewModel.sendMessage("Hello") }
        let stop = Task { viewModel.stopGenerating() }
        await stop.value

        #expect(!(await send.value))
        // Lets the stopped work run to its end
        try? await Task.sleep(for: .milliseconds(20))
        #expect(!viewModel.isGenerating)
        #expect(service.requests.isEmpty)
        #expect(await viewModel.sendMessage("Again"))
        #expect(viewModel.displayedEntries.count == 18)
    }

    @Test("Stopping with nothing in progress changes nothing")
    func testStopWhenIdle() {
        let viewModel = ChatViewModel(
            service: ScriptedModelService(),
            transcript: transcript(turns: 1),
            defaults: makeDefaults()
        )
        let session = viewModel.session

        viewModel.stopGenerating()

        #expect(viewModel.session === session)
    }

    // MARK: - Examples

    @Test("An example publishes the service's structured answer")
    func testExampleUsesService() async {
        let viewModel = ContentViewModel(service: ScriptedModelService())

        await viewModel.generateRecipe(prompt: "Pasta")

        #expect(viewModel.generatedRecipe?.name == "Scripted Pasta")
        #expect(viewModel.errorMessage == nil)
    }

    @Test("The quick example gets a plain answer")
    func testQuickResponseUsesService() async {
        let viewModel = ContentViewModel(service: ScriptedModelService())

        let answer = await viewModel.generateQuickResponse(prompt: "Hi")

        #expect(answer == reply(to: "Hi", earlierMessages: 0))
    }

    // MARK: - Launch

    @Test("Only the launch argument chooses the scripted model")
    func testScriptParsing() {
        let argument = ScriptedModelService.launchArgument
        // UI tests pass this exact string from another process.
        #expect(argument == "-uiTestModel")

        #expect(ScriptedModelService.script(in: ["Prysm", argument, "hold"]) == .hold)
        #expect(ScriptedModelService.script(in: ["Prysm", argument, "fail-once"]) == .failOnce)
        #expect(ScriptedModelService.script(in: ["Prysm", argument, "overflow-once"]) == .overflowOnce)
        #expect(ScriptedModelService.script(in: ["Prysm", argument, "holdd"]) == .reply)
        #expect(ScriptedModelService.script(in: ["Prysm", argument]) == .reply)
        #expect(ScriptedModelService.script(in: ["Prysm"]) == nil)

        #expect(ModelServiceFactory.makeForLaunch(arguments: ["Prysm", argument, "reply"]) is ScriptedModelService)
        #expect(ModelServiceFactory.makeForLaunch(arguments: ["Prysm"]) is LiveModelService)
    }

    // MARK: - Edge Cases

    @Test("Whitespace-only messages are ignored without starting generation")
    func testWhitespaceMessageIsIgnored() async {
        let store = makeStore()
        defer { remove(store) }
        let viewModel = ChatViewModel(service: ScriptedModelService(), library: ChatLibrary(store: store), defaults: makeDefaults())

        let emptyHandled = await viewModel.sendMessage("")
        let blankHandled = await viewModel.sendMessage("   \n\t  ")

        #expect(!emptyHandled)
        #expect(!blankHandled)
        #expect(!viewModel.isGenerating)
        #expect(viewModel.displayedEntries.isEmpty)
    }

    @Test("External CancellationError returns the unanswered message and cleans up prompts")
    func testExternalCancellationReturnsUnansweredMessage() async {
        let store = makeStore()
        defer { remove(store) }
        let viewModel = ChatViewModel(service: CancellingModelService(), library: ChatLibrary(store: store), defaults: makeDefaults())

        let handled = await viewModel.sendMessage("Hello?")

        #expect(!handled)
        #expect(!viewModel.isGenerating)
        #expect(viewModel.displayedEntries.isEmpty)
        #expect(!viewModel.showError)
    }
}

private final class CancellingModelService: ModelService {
    var availability: SystemLanguageModel.Availability { .available }
    var contextSize: Int { 4096 }

    func makeSession(instructions: String) -> any ModelSession {
        CancellingModelSession(transcript: Transcript(entries: []))
    }

    func makeSession(transcript: Transcript) -> any ModelSession {
        CancellingModelSession(transcript: transcript)
    }

    func generate<Content: Generable & Sendable>(
        _ type: Content.Type,
        from prompt: String,
        instructions: String?
    ) async throws -> Content {
        throw CancellationError()
    }
}

@Observable
private final class CancellingModelSession: ModelSession {
    var transcript: Transcript

    init(transcript: Transcript) {
        self.transcript = transcript
    }

    @MainActor
    private func appendPrompt(_ prompt: String) {
        var entries = Array(transcript)
        entries.append(.prompt(Transcript.Prompt(
            id: UUID().uuidString,
            segments: [.text(Transcript.TextSegment(content: prompt))]
        )))
        transcript = Transcript(entries: entries)
    }

    func streamResponse(
        to prompt: String,
        options: GenerationOptions,
        onPartial: (String) -> Void
    ) async throws {
        await appendPrompt(prompt)
        throw CancellationError()
    }

    func respond(to prompt: String, options: GenerationOptions) async throws -> String {
        throw CancellationError()
    }

    func rate(_ sentiment: LanguageModelFeedback.Sentiment) {}
}
#endif
