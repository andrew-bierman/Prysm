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

    private func makeDirectory() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("PrysmTests.ConversationPersistence.\(UUID().uuidString)", isDirectory: true)
    }

    /// A new store on the same file stands in for a relaunch.
    private func makeStore(in directory: URL) -> ConversationStore {
        ConversationStore(fileURL: directory.appendingPathComponent("conversation.json", isDirectory: false))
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
        store: ConversationStore?
    ) -> ChatViewModel {
        ChatViewModel(
            session: LanguageModelSession(transcript: Transcript(entries: entries)),
            store: store
        )
    }

    private func savedData(_ store: ConversationStore) -> Data? {
        try? Data(contentsOf: store.fileURL)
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
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let original = makeViewModel(
            showing: [
                prompt("p1", "First question"), response("r1", "First\nanswer"),
                prompt("p2", "Second question 🌈"), response("r2", "Second answer")
            ],
            store: makeStore(in: directory)
        )
        // Claims the store and, because there is history already, saves it.
        original.restoreSavedConversation()

        let relaunched = ChatViewModel(store: makeStore(in: directory))
        #expect(!relaunched.hasConversationHistory)
        relaunched.restoreSavedConversation()

        #expect(relaunched.hasConversationHistory)
        #expect(relaunched.displayedEntries.map(\.id) == ["p1", "r1", "p2", "r2"])
        #expect(relaunched.formattedTranscriptForExport() == original.formattedTranscriptForExport())
        #expect(relaunched.formattedTranscriptForExport().contains("Assistant: First\nanswer"))
    }

    @Test("A short restored chat is given to the model in full")
    func testRestoredChatReachesLiveSession() {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        makeStore(in: directory).save([prompt("p1"), response("r1")])

        let viewModel = ChatViewModel(store: makeStore(in: directory))
        viewModel.restoreSavedConversation()

        let live = Array(viewModel.session.transcript)
        #expect(ConversationDisplay.conversationEntries(in: live).map(\.id) == ["p1", "r1"])
    }

    @Test("A long restored chat is shown in full but only recent turns reach the model")
    func testLongRestoredChatIsTrimmedForModel() {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        // Each turn is under 300 tokens and all of them together are over
        // 16,000, so this holds for any context window the settings allow.
        let entries = (0..<60).flatMap { index -> [Transcript.Entry] in
            [
                prompt("p\(index)", "Question \(index)"),
                response("r\(index)", String(repeating: "a", count: 1200))
            ]
        }
        makeStore(in: directory).save(entries)

        let viewModel = ChatViewModel(store: makeStore(in: directory))
        viewModel.restoreSavedConversation()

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
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let viewModel = ChatViewModel(store: makeStore(in: directory))
        viewModel.restoreSavedConversation()
        #expect(!viewModel.hasConversationHistory)

        makeStore(in: directory).save([prompt("p1"), response("r1")])
        let session = viewModel.session
        viewModel.restoreSavedConversation()

        #expect(!viewModel.hasConversationHistory)
        #expect(viewModel.session === session)
    }

    @Test("A trailing unanswered prompt is not saved")
    func testTrailingPromptIsNotSaved() {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = makeStore(in: directory)
        let viewModel = makeViewModel(showing: [prompt("p1"), response("r1"), prompt("p2")], store: store)

        viewModel.restoreSavedConversation()

        #expect(store.load().map(\.id) == ["p1", "r1"])
        #expect(viewModel.displayedEntries.map(\.id) == ["p1", "r1", "p2"])
    }

    @Test("A chat with no answers does not overwrite a saved one")
    func testUnansweredChatDoesNotOverwrite() {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        makeStore(in: directory).save([prompt("p1"), response("r1")])
        let store = makeStore(in: directory)
        let viewModel = makeViewModel(showing: [prompt("p2")], store: store)

        viewModel.restoreSavedConversation()
        viewModel.persistConversation()

        // It could have written, so only the missing answer explains the result.
        #expect(store.isOwned(by: viewModel))
        #expect(store.load().map(\.id) == ["p1", "r1"])
    }

    // MARK: - Clearing

    /// Restores a saved chat, runs `action`, and checks that nothing is left
    /// to restore next time.
    private func expectSavedChatDeleted(by action: @MainActor (ChatViewModel) -> Void) {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = makeStore(in: directory)
        store.save([prompt("p1"), response("r1")])
        let viewModel = ChatViewModel(store: store)
        viewModel.restoreSavedConversation()
        #expect(viewModel.hasConversationHistory)
        #expect(savedData(store) != nil)

        action(viewModel)

        #expect(!viewModel.hasConversationHistory)
        #expect(savedData(store) == nil)

        let relaunched = ChatViewModel(store: makeStore(in: directory))
        relaunched.restoreSavedConversation()
        #expect(!relaunched.hasConversationHistory)
    }

    @Test("Clearing the chat deletes the saved copy")
    func testClearChatDeletesSavedChat() {
        expectSavedChatDeleted { $0.clearChat() }
    }

    @Test("Refreshing the session deletes the saved copy")
    func testRefreshSessionDeletesSavedChat() {
        expectSavedChatDeleted { $0.refreshSession() }
    }

    @Test("Updating the instructions deletes the saved copy")
    func testUpdateInstructionsDeletesSavedChat() {
        expectSavedChatDeleted { $0.updateInstructions("Answer in French") }
    }

    // MARK: - Several windows

    @Test("A second window does not restore, save or delete the first window's chat")
    func testSecondWindowLeavesSavedChatAlone() {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = makeStore(in: directory)
        store.save([prompt("p1"), response("r1")])
        let first = ChatViewModel(store: store)
        first.restoreSavedConversation()
        #expect(store.isOwned(by: first))
        let saved = savedData(store)
        #expect(saved != nil)

        let emptyWindow = ChatViewModel(store: store)
        emptyWindow.restoreSavedConversation()
        #expect(!emptyWindow.hasConversationHistory)

        let otherChat = makeViewModel(showing: [prompt("p2"), response("r2")], store: store)
        otherChat.restoreSavedConversation()
        otherChat.persistConversation()
        #expect(savedData(store) == saved)

        otherChat.clearChat()
        #expect(savedData(store) == saved)
        otherChat.refreshSession()
        #expect(savedData(store) == saved)

        #expect(first.displayedEntries.map(\.id) == ["p1", "r1"])
        withExtendedLifetime(first) {}
    }

    /// Restores in its own scope and without `#expect`, so nothing here can
    /// keep the view model alive after returning.
    private func openAndCloseWindow(
        on store: ConversationStore,
        whileOpen action: () -> Void = {}
    ) -> (owned: Bool, isReleased: () -> Bool) {
        let viewModel = ChatViewModel(store: store)
        viewModel.restoreSavedConversation()
        action()
        let owned = store.isOwned(by: viewModel)
        return (owned, { [weak viewModel] in viewModel == nil })
    }

    @Test("Closing the owning window lets the next one restore the chat")
    func testNextWindowTakesOver() {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = makeStore(in: directory)
        store.save([prompt("p1"), response("r1")])

        let closed = openAndCloseWindow(on: store)
        #expect(closed.owned)
        #expect(closed.isReleased())

        let next = ChatViewModel(store: store)
        next.restoreSavedConversation()
        #expect(next.displayedEntries.map(\.id) == ["p1", "r1"])
    }

    @Test("A window that was already open saves its chat once the owner closes")
    func testOpenWindowTakesOverSaving() {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = makeStore(in: directory)
        store.save([prompt("p1"), response("r1")])
        let secondWindow = makeViewModel(showing: [prompt("p2"), response("r2")], store: store)

        let closed = openAndCloseWindow(on: store, whileOpen: {
            secondWindow.restoreSavedConversation()
        })
        #expect(closed.owned)
        #expect(closed.isReleased())
        #expect(store.load().map(\.id) == ["p1", "r1"])

        secondWindow.persistConversation()
        #expect(store.load().map(\.id) == ["p2", "r2"])

        secondWindow.clearChat()
        #expect(savedData(store) == nil)
    }

    @Test("Applying instructions in an empty window keeps a closed window's saved chat")
    func testApplyInstructionsInEmptyWindowKeepsSavedChat() {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = makeStore(in: directory)
        store.save([prompt("p1"), response("r1")])
        let secondWindow = ChatViewModel(store: store)

        let closed = openAndCloseWindow(on: store, whileOpen: {
            secondWindow.restoreSavedConversation()
        })
        #expect(closed.isReleased())
        #expect(!secondWindow.hasConversationHistory)

        #expect(secondWindow.applyInstructionsIfEmpty())

        #expect(store.load().map(\.id) == ["p1", "r1"])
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

        let chat = makeViewModel(showing: [prompt("p1"), response("r1")], store: nil)
        chat.restoreSavedConversation()
        chat.persistConversation()
        #expect(chat.displayedEntries.map(\.id) == ["p1", "r1"])
        chat.clearChat()
        #expect(!chat.hasConversationHistory)
    }

    // MARK: - Failed sends

    @Test("Discarding unanswered prompts keeps every answered turn")
    func testDiscardUnansweredPrompts() {
        let viewModel = makeViewModel(
            showing: [prompt("p1"), response("r1"), prompt("p2"), prompt("p3")],
            store: nil
        )

        viewModel.discardUnansweredPrompts()

        #expect(viewModel.displayedEntries.map(\.id) == ["p1", "r1"])

        let session = viewModel.session
        viewModel.discardUnansweredPrompts()
        #expect(viewModel.session === session)
    }

    @Test("Sending while the model is unavailable fails and keeps the saved chat")
    func testSendWhileUnavailable() async {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = makeStore(in: directory)
        store.save([prompt("p1"), response("r1")])
        let viewModel = ChatViewModel(
            store: store,
            availability: { .unavailable(.appleIntelligenceNotEnabled) }
        )
        viewModel.restoreSavedConversation()
        let saved = savedData(store)
        #expect(saved != nil)

        let wasHandled = await viewModel.sendMessage("Are you there?")

        #expect(!wasHandled)
        #expect(viewModel.showError)
        #expect(viewModel.errorMessage == ChatViewModel.availabilityErrorMessage(for: .appleIntelligenceNotEnabled))
        #expect(!viewModel.isLoading)
        #expect(viewModel.displayedEntries.map(\.id) == ["p1", "r1"])
        #expect(savedData(store) == saved)
    }
}
