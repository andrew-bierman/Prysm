//
//  ConversationPersistenceTests.swift
//  PrysmTests
//
//  Testing how the chat saves and restores its conversation
//

import Testing
import Foundation
import FoundationModels
@testable import Prysm

@MainActor
struct ConversationPersistenceTests {

    private func makeStore() -> ConversationStore {
        ConversationStore(directory: FileManager.default.temporaryDirectory
            .appendingPathComponent("PrysmTests.ConversationPersistence.\(UUID().uuidString)", isDirectory: true))
    }

    private func remove(_ store: ConversationStore) {
        try? FileManager.default.removeItem(at: store.directory)
    }

    /// A new library on the same store stands in for a relaunch.
    private func relaunch(_ store: ConversationStore) -> ChatViewModel {
        let viewModel = ChatViewModel(library: ChatLibrary(store: store))
        viewModel.restoreSavedConversation()
        return viewModel
    }

    /// Saves a chat as an earlier launch would have, and leaves it open.
    @discardableResult
    private func saveChat(_ entries: [Transcript.Entry], in store: ConversationStore) -> UUID {
        let viewModel = makeViewModel(showing: entries, library: ChatLibrary(store: store))
        viewModel.restoreSavedConversation()
        return viewModel.chatID
    }

    private func savedIDs(_ store: ConversationStore, _ id: UUID) -> [String]? {
        store.loadChat(id)?.messages.map(\.id)
    }

    private func prompt(_ id: String, _ text: String = "hello") -> Transcript.Entry {
        .prompt(Transcript.Prompt(
            id: id,
            segments: [.text(Transcript.TextSegment(content: text))]
        ))
    }

    private func response(_ id: String, _ text: String = "world") -> Transcript.Entry {
        .response(Transcript.Response(
            id: id,
            assetIDs: [],
            segments: [.text(Transcript.TextSegment(content: text))]
        ))
    }

    private func makeViewModel(
        showing entries: [Transcript.Entry],
        library: ChatLibrary = ChatLibrary(),
        service: any ModelService = LiveModelService()
    ) -> ChatViewModel {
        ChatViewModel(service: service, transcript: Transcript(entries: entries), library: library)
    }

    private func isInstructions(_ entry: Transcript.Entry?) -> Bool {
        if case .instructions = entry { return true }
        return false
    }

    private func isPrompt(_ entry: Transcript.Entry?) -> Bool {
        if case .prompt = entry { return true }
        return false
    }

    // MARK: - Save and restore

    @Test("A saved chat is restored with the same messages after a relaunch")
    func testSaveThenRestore() {
        let store = makeStore()
        defer { remove(store) }
        let original = makeViewModel(
            showing: [
                prompt("p1", "First question"), response("r1", "First\nanswer"),
                prompt("p2", "Second question 🌈"), response("r2", "Second answer")
            ],
            library: ChatLibrary(store: store)
        )
        // Saves the chat, because there is history already.
        original.restoreSavedConversation()

        let relaunched = ChatViewModel(library: ChatLibrary(store: store))
        #expect(!relaunched.hasConversationHistory)
        relaunched.restoreSavedConversation()

        #expect(relaunched.chatID == original.chatID)
        #expect(relaunched.chatTitle == "First question")
        #expect(relaunched.displayedEntries.map(\.id) == ["p1", "r1", "p2", "r2"])
        #expect(relaunched.formattedTranscriptForExport() == original.formattedTranscriptForExport())
        #expect(relaunched.formattedTranscriptForExport().contains("Assistant: First\nanswer"))
    }

    @Test("The chat an earlier version saved opens on the first launch after updating")
    func testEarlierChatOpensAfterUpdating() async throws {
        let store = makeStore()
        defer { remove(store) }
        try FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
        try Data("""
        {"version":1,"messages":[{"id":"p1","role":"user","text":"Hi"},{"id":"r1","role":"assistant","text":"Hello"}]}
        """.utf8).write(to: store.earlierChatURL)

        for launch in 1...2 {
            let viewModel = relaunch(store)
            #expect(viewModel.displayedEntries.map(\.id) == ["p1", "r1"], "Launch \(launch)")
            await viewModel.library.loadAll()
            #expect(viewModel.library.chats.map(\.title) == ["Hi"], "Launch \(launch)")
        }
    }

    @Test("A short restored chat is given to the model in full")
    func testRestoredChatReachesLiveSession() {
        let store = makeStore()
        defer { remove(store) }
        saveChat([prompt("p1"), response("r1")], in: store)

        let viewModel = relaunch(store)

        let live = Array(viewModel.session.transcript)
        #expect(ConversationDisplay.conversationEntries(in: live).map(\.id) == ["p1", "r1"])
    }

    /// Each turn is under 300 tokens and all of them together are over 16,000,
    /// so this does not fit any context window the settings allow.
    private var longChat: [Transcript.Entry] {
        (0..<60).flatMap { index in
            [
                prompt("p\(index)", "Question \(index)"),
                response("r\(index)", String(repeating: "a", count: 1200))
            ]
        }
    }

    @Test("A long chat is shown in full but only recent turns reach the model", arguments: [true, false])
    func testLongRestoredChatIsTrimmedForModel(relaunches: Bool) {
        let store = makeStore()
        defer { remove(store) }
        let entries = longChat
        let id = saveChat(entries, in: store)

        let viewModel = relaunch(store)
        if !relaunches {
            // Coming back from another chat goes the same way as a relaunch.
            viewModel.startNewChat()
            #expect(viewModel.openChat(id))
        }

        let live = Array(viewModel.session.transcript)
        let liveConversation = ConversationDisplay.conversationEntries(in: live)
        #expect(isInstructions(live.first) == !viewModel.instructions.isEmpty)
        #expect(!liveConversation.isEmpty)
        #expect(liveConversation.count < entries.count)
        #expect(isPrompt(liveConversation.first))
        #expect(liveConversation.map(\.id) == entries.suffix(liveConversation.count).map(\.id))

        #expect(viewModel.displayedEntries.map(\.id) == entries.map(\.id))
    }

    @Test("Restoring happens only once")
    func testRestoreIsOnceOnly() {
        let store = makeStore()
        defer { remove(store) }
        let viewModel = relaunch(store)
        #expect(!viewModel.hasConversationHistory)

        saveChat([prompt("p1"), response("r1")], in: store)
        let session = viewModel.session
        viewModel.restoreSavedConversation()

        #expect(!viewModel.hasConversationHistory)
        #expect(viewModel.session === session)
    }

    @Test("A trailing unanswered prompt is not saved")
    func testTrailingPromptIsNotSaved() {
        let store = makeStore()
        defer { remove(store) }
        let viewModel = makeViewModel(
            showing: [prompt("p1"), response("r1"), prompt("p2")],
            library: ChatLibrary(store: store)
        )

        viewModel.restoreSavedConversation()

        #expect(savedIDs(store, viewModel.chatID) == ["p1", "r1"])
        #expect(viewModel.displayedEntries.map(\.id) == ["p1", "r1", "p2"])
    }

    @Test("A chat with no answers is not saved")
    func testUnansweredChatIsNotSaved() {
        let store = makeStore()
        defer { remove(store) }
        saveChat([prompt("p1"), response("r1")], in: store)
        let viewModel = makeViewModel(showing: [prompt("p2")], library: ChatLibrary(store: store))

        viewModel.restoreSavedConversation()
        viewModel.persistConversation()

        #expect(store.loadAllChats().map { $0.messages.map(\.id) } == [["p1", "r1"]])
    }

    // MARK: - Switching

    @Test("A new chat keeps the old one, and a relaunch shows the empty chat")
    func testNewChatKeepsOldOne() async {
        let store = makeStore()
        defer { remove(store) }
        let id = saveChat([prompt("p1"), response("r1")], in: store)
        let viewModel = relaunch(store)

        viewModel.startNewChat()

        #expect(!viewModel.hasConversationHistory)
        #expect(viewModel.chatID != id)
        #expect(savedIDs(store, id) == ["p1", "r1"])

        let relaunched = relaunch(store)
        #expect(!relaunched.hasConversationHistory)
        await relaunched.library.loadAll()
        #expect(relaunched.library.chats.map(\.id) == [id])

        #expect(relaunched.openChat(id))
        #expect(relaunched.displayedEntries.map(\.id) == ["p1", "r1"])
        #expect(relaunch(store).chatID == id)
    }

    @Test("New instructions start a new chat and keep the old one")
    func testUpdateInstructionsKeepsOldChat() {
        let store = makeStore()
        defer { remove(store) }
        let id = saveChat([prompt("p1"), response("r1")], in: store)
        let viewModel = relaunch(store)

        viewModel.updateInstructions("Answer in French")

        #expect(!viewModel.hasConversationHistory)
        #expect(viewModel.instructions.contains("Answer in French"))
        #expect(savedIDs(store, id) == ["p1", "r1"])
    }

    @Test("Deleting the open chat leaves an empty one and removes the saved copy")
    func testDeleteOpenChat() {
        let store = makeStore()
        defer { remove(store) }
        let id = saveChat([prompt("p1"), response("r1")], in: store)
        let viewModel = relaunch(store)

        #expect(viewModel.deleteChat(id))

        #expect(!viewModel.hasConversationHistory)
        #expect(viewModel.chatID != id)
        #expect(store.loadAllChats().isEmpty)
        #expect(!relaunch(store).hasConversationHistory)
    }

    @Test("Deleting another chat leaves the open one alone")
    func testDeleteOtherChat() {
        let viewModel = makeViewModel(showing: [prompt("p1"), response("r1")])
        viewModel.persistConversation()
        let id = viewModel.chatID
        viewModel.startNewChat()
        let openID = viewModel.chatID

        #expect(viewModel.deleteChat(id))

        #expect(viewModel.chatID == openID)
        #expect(viewModel.library.chats.isEmpty)
        #expect(!viewModel.openChat(id), "A deleted chat cannot be opened")
    }

    @Test("Switching resets ratings, errors and the session count")
    func testSwitchResetsState() {
        let viewModel = makeViewModel(showing: [prompt("p1"), response("r1")])
        viewModel.submitFeedback(for: "r1", sentiment: .positive)
        viewModel.errorMessage = "Something"
        viewModel.showError = true
        viewModel.sessionCount = 3

        viewModel.startNewChat()

        #expect(viewModel.feedbackState.isEmpty)
        #expect(viewModel.errorMessage == nil)
        #expect(!viewModel.showError)
        #expect(viewModel.sessionCount == 1)
    }

    // MARK: - Several windows

    @Test("Another window lists an open chat but cannot open, change or delete it")
    func testSecondWindowLeavesOpenChatAlone() {
        let store = makeStore()
        defer { remove(store) }
        let id = saveChat([prompt("p1"), response("r1")], in: store)
        let library = ChatLibrary(store: store)
        let first = ChatViewModel(library: library)
        first.restoreSavedConversation()
        #expect(first.chatID == id)

        let second = ChatViewModel(library: library)
        second.restoreSavedConversation()

        #expect(!second.hasConversationHistory)
        #expect(library.chats.map(\.id) == [id])
        #expect(library.isOpenElsewhere(id, for: second))
        #expect(!second.openChat(id))
        #expect(!second.deleteChat(id))
        #expect(!second.hasConversationHistory)
        #expect(savedIDs(store, id) == ["p1", "r1"])
        #expect(first.displayedEntries.map(\.id) == ["p1", "r1"])

        // Leaving the chat frees it.
        first.startNewChat()
        #expect(second.openChat(id))
        #expect(second.displayedEntries.map(\.id) == ["p1", "r1"])
        #expect(!first.openChat(id))
    }

    @Test("Deleting all chats from one window closes the chat in another, and it stays gone")
    func testDeleteAllClosesOpenChats() {
        let store = makeStore()
        defer { remove(store) }
        saveChat([prompt("p1"), response("r1")], in: store)
        let library = ChatLibrary(store: store)
        let first = ChatViewModel(library: library)
        first.restoreSavedConversation()
        let second = ChatViewModel(library: library)
        second.restoreSavedConversation()

        library.deleteAll()

        #expect(!first.hasConversationHistory)
        first.persistConversation()
        #expect(library.chats.isEmpty)
        #expect(store.loadAllChats().isEmpty)
        withExtendedLifetime(second) {}
    }

    /// Restores in its own scope and without `#expect`, so nothing here can
    /// keep the view model alive after returning.
    private func openAndCloseWindow(on library: ChatLibrary) -> (chatID: UUID, isReleased: () -> Bool) {
        let viewModel = ChatViewModel(library: library)
        viewModel.restoreSavedConversation()
        return (viewModel.chatID, { [weak viewModel] in viewModel == nil })
    }

    @Test("Closing a window lets the next one restore its chat")
    func testNextWindowTakesOver() {
        let store = makeStore()
        defer { remove(store) }
        let id = saveChat([prompt("p1"), response("r1")], in: store)
        let library = ChatLibrary(store: store)

        let closed = openAndCloseWindow(on: library)
        #expect(closed.chatID == id)
        #expect(closed.isReleased())

        let next = ChatViewModel(library: library)
        next.restoreSavedConversation()
        #expect(next.displayedEntries.map(\.id) == ["p1", "r1"])
    }

    @Test("Applying instructions in an empty window keeps every saved chat")
    func testApplyInstructionsInEmptyWindowKeepsSavedChat() {
        let store = makeStore()
        defer { remove(store) }
        let id = saveChat([prompt("p1"), response("r1")], in: store)
        let viewModel = relaunch(store)
        viewModel.startNewChat()

        #expect(viewModel.applyInstructionsIfEmpty())

        #expect(savedIDs(store, id) == ["p1", "r1"])
    }

    // MARK: - Without a store

    @Test("A chat without a store works and keeps its session")
    func testViewModelWithoutStore() {
        let empty = ChatViewModel()
        let emptySession = empty.session
        empty.restoreSavedConversation()
        empty.persistConversation()
        #expect(!empty.hasConversationHistory)
        #expect(empty.session === emptySession)

        let chat = makeViewModel(showing: [prompt("p1"), response("r1")])
        chat.restoreSavedConversation()
        chat.persistConversation()
        #expect(chat.displayedEntries.map(\.id) == ["p1", "r1"])
        chat.deleteChat(chat.chatID)
        #expect(!chat.hasConversationHistory)
    }

    // MARK: - Failed sends

    @Test("Discarding unanswered prompts keeps every answered turn")
    func testDiscardUnansweredPrompts() {
        let viewModel = makeViewModel(
            showing: [prompt("p1"), response("r1"), prompt("p2"), prompt("p3")]
        )

        viewModel.discardUnansweredPrompts()

        #expect(viewModel.displayedEntries.map(\.id) == ["p1", "r1"])

        let session = viewModel.session
        viewModel.discardUnansweredPrompts()
        #expect(viewModel.session === session)
    }

    @Test("Sending while the model is unavailable fails and keeps the saved chat")
    func testSendWhileUnavailable() async {
        let store = makeStore()
        defer { remove(store) }
        let id = saveChat([prompt("p1"), response("r1")], in: store)
        let viewModel = ChatViewModel(
            service: ScriptedModelService(availability: .unavailable(.appleIntelligenceNotEnabled)),
            library: ChatLibrary(store: store)
        )
        viewModel.restoreSavedConversation()
        let saved = store.loadChat(id)
        #expect(saved != nil)

        let wasHandled = await viewModel.sendMessage("Are you there?")

        #expect(!wasHandled)
        #expect(viewModel.showError)
        #expect(viewModel.errorMessage == ModelUnavailabilityReason.appleIntelligenceNotEnabled.descriptionText)
        #expect(!viewModel.isLoading)
        #expect(viewModel.displayedEntries.map(\.id) == ["p1", "r1"])
        #expect(store.loadChat(id) == saved)
    }
}
