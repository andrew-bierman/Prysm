//
//  ConversationStoreTests.swift
//  PrysmTests
//
//  Testing the on-disk copies of chats
//

import Testing
import Foundation
import FoundationModels
@testable import Prysm

@MainActor
struct ConversationStoreTests {

    /// The directory does not exist yet, as on a first launch.
    private func makeStore() -> ConversationStore {
        ConversationStore(directory: FileManager.default.temporaryDirectory
            .appendingPathComponent("PrysmTests.ConversationStore.\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("Conversation", isDirectory: true))
    }

    private func remove(_ store: ConversationStore) {
        try? FileManager.default.removeItem(at: store.directory.deletingLastPathComponent())
    }

    private func makeChat(_ ids: String..., id: UUID = UUID()) -> StoredChat {
        StoredChat(id: id, created: Date(timeIntervalSince1970: 1_700_000_000.25), messages: ids.map {
            StoredMessage(id: $0, role: $0.hasPrefix("p") ? .user : .assistant, text: "Text of \($0)")
        })
    }

    private func data(_ url: URL) -> Data? {
        try? Data(contentsOf: url)
    }

    private func write(_ data: Data, to url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data.write(to: url)
    }

    private func prompt(_ id: String, segments: [String]) -> Transcript.Entry {
        .prompt(Transcript.Prompt(
            id: id,
            segments: segments.map { .text(Transcript.TextSegment(content: $0)) }
        ))
    }

    private func prompt(_ id: String, _ text: String = "hello") -> Transcript.Entry {
        prompt(id, segments: [text])
    }

    private func response(_ id: String, _ text: String = "world") -> Transcript.Entry {
        .response(Transcript.Response(
            id: id,
            assetIDs: [],
            segments: [.text(Transcript.TextSegment(content: text))]
        ))
    }

    private func instructions(_ id: String) -> Transcript.Entry {
        .instructions(Transcript.Instructions(
            id: id,
            segments: [.text(Transcript.TextSegment(content: "be helpful"))],
            toolDefinitions: []
        ))
    }

    // MARK: - Messages

    @Test("Stored messages join text segments and skip entries without text")
    func testStoredMessageFromEntry() {
        #expect(
            StoredMessage(entry: prompt("p1", segments: ["one", "two"]))
                == StoredMessage(id: "p1", role: .user, text: "one two")
        )
        #expect(StoredMessage(entry: prompt("p2", segments: [])) == nil)
        #expect(StoredMessage(entry: response("r1", "")) == nil)
        #expect(StoredMessage(entry: instructions("i1")) == nil)
    }

    @Test("A message keeps its ID, role and text when it becomes an entry again")
    func testStoredMessageRoundTrip() {
        for entry in [prompt("p1", "Line one\nLine two\r\n\n\tمرحبا"), response("r1", "  padded  ")] {
            let message = StoredMessage(entry: entry)
            #expect(message?.entry.id == entry.id)
            #expect(message.flatMap { StoredMessage(entry: $0.entry) } == message)
        }
    }

    // MARK: - Titles

    @Test("A title is the first message on one line, shortened when very long")
    func testTitles() {
        func title(_ text: String) -> String {
            StoredChat.title(for: [StoredMessage(id: "p", role: .user, text: text)])
        }
        #expect(title("What is Prysm?") == "What is Prysm?")
        #expect(title("  Two\n\nlines \t here ") == "Two lines here")
        #expect(title(" \n ") == "Untitled Chat")
        #expect(title(String(repeating: "👩‍👩‍👧‍👦", count: 81)) == String(repeating: "👩‍👩‍👧‍👦", count: 80) + "…")
        #expect(StoredChat.title(for: []) == "Untitled Chat")
    }

    // MARK: - Save and load

    @Test("A saved chat loads unchanged")
    func testRoundTrip() {
        let store = makeStore()
        defer { remove(store) }
        var chat = StoredChat(id: UUID(), created: Date(), messages: [
            StoredMessage(id: "z", role: .user, text: "Grüße 👩‍👩‍👧‍👦 \"quoted\" \\ 日本語"),
            StoredMessage(id: "a", role: .assistant, text: "Line one\nLine two\r\n\n\tمرحبا"),
            StoredMessage(id: "m", role: .user, text: "  padded  "),
            StoredMessage(id: "b", role: .assistant, text: "done")
        ])
        chat.title = "Renamed ✏️"
        chat.hasCustomTitle = true

        #expect(store.save(chat))

        #expect(store.loadChat(chat.id) == chat)
        #expect(store.loadAllChats() == [chat])
    }

    @Test("Saving replaces the chat's previous file and no other")
    func testSaveOverwrites() {
        let store = makeStore()
        defer { remove(store) }
        let other = makeChat("p9", "r9")
        var chat = makeChat("p1", "r1")
        #expect(store.save(other))
        #expect(store.save(chat))

        chat.messages = makeChat("p1", "r1", "p2", "r2").messages
        #expect(store.save(chat))

        #expect(store.loadChat(chat.id) == chat)
        #expect(store.loadChat(other.id) == other)
        #expect(store.loadAllChats().count == 2)
    }

    @Test("Nothing loads from a missing directory")
    func testLoadMissing() {
        let store = makeStore()

        #expect(store.loadChat(UUID()) == nil)
        #expect(store.loadAllChats().isEmpty)
        #expect(store.loadOpenChatID() == nil)
        #expect(store.importEarlierChat() == nil)
        #expect(!FileManager.default.fileExists(atPath: store.directory.path))
    }

    @Test("Unreadable files stay as they are while other chats load")
    func testUnreadableFiles() throws {
        let store = makeStore()
        defer { remove(store) }
        let chat = makeChat("p1", "r1")
        #expect(store.save(chat))

        let corrupt = store.fileURL(for: UUID())
        try write(Data("{\"version\": 2, \"messages\": [{".utf8), to: corrupt)
        // Valid in every way except its version
        let future = makeChat("p2", "r2")
        let json = try #require(String(data: JSONEncoder().encode(future), encoding: .utf8))
        let futureURL = store.fileURL(for: future.id)
        try write(Data(json.utf8), to: futureURL)
        #expect(store.loadChat(future.id) == future)
        try write(Data(json.replacingOccurrences(of: "\"version\":2", with: "\"version\":3").utf8), to: futureURL)
        // The same chat under another name
        let copy = store.fileURL(for: UUID())
        try write(JSONEncoder().encode(chat), to: copy)
        let before = [corrupt, futureURL, copy].map(data)

        #expect(store.loadAllChats() == [chat])
        #expect(store.loadChat(future.id) == nil)

        #expect([corrupt, futureURL, copy].map(data) == before)
        #expect(!before.contains(nil))
    }

    @Test("A repeated message ID is loaded once")
    func testRepeatedMessageIDs() {
        let store = makeStore()
        defer { remove(store) }
        let chat = makeChat("p1", "r1", "p1")
        #expect(store.save(chat))

        #expect(store.loadChat(chat.id)?.messages.map(\.id) == ["p1", "r1"])
    }

    @Test("A failed write reports it and keeps the previous file")
    func testFailedWrite() throws {
        let store = makeStore()
        defer { remove(store) }
        // A file where the directory should be makes every write fail
        try write(Data("in the way".utf8), to: store.directory)

        #expect(!store.save(makeChat("p1", "r1")))
        #expect(data(store.directory) == Data("in the way".utf8))
    }

    // MARK: - Delete

    @Test("Deleting removes one chat, and deleting a missing one is harmless")
    func testDelete() {
        let store = makeStore()
        defer { remove(store) }
        let chat = makeChat("p1", "r1")
        let other = makeChat("p2", "r2")
        #expect(store.save(chat))
        #expect(store.save(other))

        #expect(store.deleteChat(chat.id))
        #expect(store.deleteChat(chat.id))

        #expect(!FileManager.default.fileExists(atPath: store.fileURL(for: chat.id).path))
        #expect(store.loadAllChats() == [other])
    }

    // MARK: - Open chat

    @Test("The open chat is remembered until it is cleared")
    func testOpenChat() {
        let store = makeStore()
        defer { remove(store) }
        let id = UUID()

        store.saveOpenChatID(id)
        #expect(store.loadOpenChatID() == id)

        store.saveOpenChatID(nil)
        #expect(store.loadOpenChatID() == nil)
        store.saveOpenChatID(nil)
    }

    // MARK: - Import

    /// Writes the file an earlier version of the app would have left.
    private func writeEarlierChat(_ ids: String..., version: Int = 1, in store: ConversationStore) throws {
        let messages = ids.map { "{\"id\":\"\($0)\",\"role\":\"\($0.hasPrefix("p") ? "user" : "assistant")\",\"text\":\"Text of \($0)\"}" }
        try write(
            Data("{\"version\":\(version),\"messages\":[\(messages.joined(separator: ","))]}".utf8),
            to: store.earlierChatURL
        )
    }

    @Test("The chat an earlier version saved is imported once, with every message")
    func testImport() throws {
        let store = makeStore()
        defer { remove(store) }
        try writeEarlierChat("p1", "r1", "p2", "r2", in: store)

        let id = try #require(store.importEarlierChat())

        #expect(store.loadAllChats().map(\.id) == [id])
        let chat = try #require(store.loadChat(id))
        #expect(chat.messages == makeChat("p1", "r1", "p2", "r2").messages)
        #expect(chat.title == "Text of p1")
        #expect(!FileManager.default.fileExists(atPath: store.earlierChatURL.path))

        #expect(store.importEarlierChat() == nil)
        #expect(store.loadAllChats() == [chat])
    }

    @Test("An import that stopped before removing the old file is finished, not repeated")
    func testInterruptedImport() throws {
        let store = makeStore()
        defer { remove(store) }
        try writeEarlierChat("p1", "r1", in: store)
        let id = try #require(store.importEarlierChat())
        // The old file is still there, and the chat has gone on since
        try writeEarlierChat("p1", "r1", in: store)
        let continued = makeChat("p1", "r1", "p2", "r2", id: id)
        #expect(store.save(continued))

        #expect(store.importEarlierChat() == id)

        #expect(store.loadAllChats() == [continued])
        #expect(!FileManager.default.fileExists(atPath: store.earlierChatURL.path))
    }

    @Test("A different chat from an earlier version is imported beside the first")
    func testSecondImport() throws {
        let store = makeStore()
        defer { remove(store) }
        try writeEarlierChat("p1", "r1", in: store)
        let first = try #require(store.importEarlierChat())
        try writeEarlierChat("p8", "r8", in: store)

        let second = try #require(store.importEarlierChat())

        #expect(first != second)
        #expect(store.loadChat(first)?.messages.map(\.id) == ["p1", "r1"])
        #expect(store.loadChat(second)?.messages.map(\.id) == ["p8", "r8"])

        // Stopped before the old file was removed
        try writeEarlierChat("p8", "r8", in: store)
        #expect(store.importEarlierChat() == second)
        #expect(store.loadAllChats().count == 2)
        #expect(!FileManager.default.fileExists(atPath: store.earlierChatURL.path))
    }

    @Test("An import that cannot write keeps the old file and works the next time")
    func testFailedImport() throws {
        let store = makeStore()
        defer { remove(store) }
        try writeEarlierChat("p1", "r1", in: store)
        let old = data(store.earlierChatURL)
        // A file where the directory of chats should be
        let blocker = store.fileURL(for: UUID()).deletingLastPathComponent()
        try write(Data("in the way".utf8), to: blocker)

        #expect(store.importEarlierChat() == nil)
        #expect(old != nil && data(store.earlierChatURL) == old)

        try FileManager.default.removeItem(at: blocker)
        let id = try #require(store.importEarlierChat())
        #expect(store.loadChat(id)?.messages.map(\.id) == ["p1", "r1"])
    }

    @Test("An import never replaces a file it cannot read")
    func testImportBesideUnreadableChat() throws {
        let store = makeStore()
        defer { remove(store) }
        let taken = store.fileURL(for: ConversationStore.importedChatID)
        let damaged = Data("damaged".utf8)
        try write(damaged, to: taken)
        try writeEarlierChat("p1", "r1", in: store)

        let id = try #require(store.importEarlierChat())

        #expect(id != ConversationStore.importedChatID)
        #expect(store.loadChat(id)?.messages.map(\.id) == ["p1", "r1"])
        #expect(data(taken) == damaged)
    }

    @Test("An old file that cannot be read is neither imported nor removed")
    func testUnreadableEarlierChat() throws {
        let store = makeStore()
        defer { remove(store) }

        try writeEarlierChat("p1", "r1", version: 7, in: store)
        let future = data(store.earlierChatURL)
        #expect(store.importEarlierChat() == nil)
        #expect(future != nil && data(store.earlierChatURL) == future)

        let corrupt = Data("{\"version\": 1, \"messages\": [{".utf8)
        try write(corrupt, to: store.earlierChatURL)
        #expect(store.importEarlierChat() == nil)
        #expect(data(store.earlierChatURL) == corrupt)
        #expect(store.loadAllChats().isEmpty)
    }

    // MARK: - Backup

    @Test("The conversation directory is excluded from backup")
    func testDirectoryIsExcludedFromBackup() throws {
        let store = makeStore()
        defer { remove(store) }

        // Saving twice covers the atomic replacement of an existing file.
        let chat = makeChat("p1", "r1")
        #expect(store.save(chat))
        #expect(store.save(chat))

        #expect(store.fileURL(for: chat.id).path.hasPrefix(store.directory.path + "/"))
        #expect(FileManager.default.fileExists(atPath: store.fileURL(for: chat.id).path))

        // A fresh URL, so no cached resource values are read.
        let saved = URL(fileURLWithPath: store.directory.path, isDirectory: true)
        let values = try saved.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #if os(macOS)
        // CSBackupSetItemExcluded / Time Machine exclusion is a no-op on some macOS CI VM volumes.
        withKnownIssue("Time Machine backup exclusion is not persisted on all macOS volumes", isIntermittent: true) {
            #expect(values.isExcludedFromBackup == true)
        }
        #else
        #expect(values.isExcludedFromBackup == true)
        #endif
    }

    @Test("loadAllChats loads many chats across parallel workers and skips invalid files")
    func testLoadAllChatsParallelBatch() throws {
        let store = makeStore()
        defer { remove(store) }

        let expected = (0..<40).map { index in
            makeChat("p\(index)", "r\(index)")
        }
        for chat in expected {
            #expect(store.save(chat))
        }
        // Non-UUID and corrupt UUID files should be ignored without affecting valid chats.
        try write(Data("not-json".utf8), to: store.fileURL(for: UUID()))
        let nonUUIDURL = store.directory.appendingPathComponent("chats/notes.json", isDirectory: false)
        try write(Data("{}".utf8), to: nonUUIDURL)

        let loaded = store.loadAllChats()
        #expect(Set(loaded.map(\.id)) == Set(expected.map(\.id)))
        #expect(loaded.count == expected.count)
    }

    @Test("Single-pass StoredChat decoding defaults omitted hasCustomTitle and re-creates deleted directories")
    func testSinglePassDecodeAndDirectoryRecreation() throws {
        let store = makeStore()
        defer { remove(store) }

        let initial = makeChat("p1", "r1")
        #expect(store.save(initial))

        // Remove the directory after first preparation; next save must recreate it cleanly.
        try FileManager.default.removeItem(at: store.directory)
        let recreated = makeChat("p2", "r2")
        #expect(store.save(recreated))
        #expect(store.loadChat(recreated.id) == recreated)

        // JSON payload omitting optional `hasCustomTitle` should decode with `hasCustomTitle == false`.
        let customID = UUID()
        let rawJSON = """
        {
          "version": 2,
          "id": "\(customID.uuidString)",
          "title": "Minimal Payload",
          "created": 1700000000,
          "updated": 1700000000,
          "messages": [{"id": "m1", "role": "user", "text": "Hello"}]
        }
        """
        try write(Data(rawJSON.utf8), to: store.fileURL(for: customID))
        let decoded = try #require(store.loadChat(customID))
        #expect(decoded.id == customID)
        #expect(decoded.title == "Minimal Payload")
        #expect(decoded.hasCustomTitle == false)
        #expect(decoded.messages.count == 1)
    }
}
