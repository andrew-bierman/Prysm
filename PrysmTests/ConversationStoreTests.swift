//
//  ConversationStoreTests.swift
//  PrysmTests
//
//  Testing the on-disk copy of the current chat
//

import Testing
import Foundation
import FoundationModels
@testable import Prysm

@MainActor
struct ConversationStoreTests {

    private final class Owner {}

    private func makeDirectory() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("PrysmTests.ConversationStore.\(UUID().uuidString)", isDirectory: true)
    }

    /// The parent directory does not exist yet, as on a first launch.
    private func fileURL(in directory: URL) -> URL {
        directory
            .appendingPathComponent("Conversation", isDirectory: true)
            .appendingPathComponent("conversation.json", isDirectory: false)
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

    private func messages(_ entries: [Transcript.Entry]) -> [StoredMessage] {
        entries.compactMap { StoredMessage(entry: $0) }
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

    // MARK: - Save and load

    @Test("A saved conversation loads with the same IDs, roles, text and order")
    func testRoundTrip() {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = fileURL(in: directory)

        ConversationStore(fileURL: url).save([
            prompt("z", "Grüße 👩‍👩‍👧‍👦 \"quoted\" \\ 日本語"),
            response("a", "Line one\nLine two\r\n\n\tمرحبا"),
            prompt("m", "  padded  "),
            response("b", "done")
        ])

        // A separate instance, as after a relaunch.
        let loaded = ConversationStore(fileURL: url).load()

        #expect(loaded.map(\.id) == ["z", "a", "m", "b"])
        #expect(messages(loaded) == [
            StoredMessage(id: "z", role: .user, text: "Grüße 👩‍👩‍👧‍👦 \"quoted\" \\ 日本語"),
            StoredMessage(id: "a", role: .assistant, text: "Line one\nLine two\r\n\n\tمرحبا"),
            StoredMessage(id: "m", role: .user, text: "  padded  "),
            StoredMessage(id: "b", role: .assistant, text: "done")
        ])
    }

    @Test("Instructions are never written to disk")
    func testInstructionsAreNotStored() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ConversationStore(fileURL: fileURL(in: directory))

        store.save([instructions("i1"), prompt("p1"), response("r1")])

        #expect(store.load().map(\.id) == ["p1", "r1"])
        let contents = try String(contentsOf: store.fileURL, encoding: .utf8)
        #expect(!contents.contains("be helpful"))
    }

    @Test("Saving replaces the previous conversation")
    func testSaveOverwrites() {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ConversationStore(fileURL: fileURL(in: directory))

        store.save([prompt("p1"), response("r1"), prompt("p2"), response("r2")])
        store.save([prompt("p3"), response("r3")])

        #expect(store.load().map(\.id) == ["p3", "r3"])
    }

    @Test("Loading a missing file returns no entries")
    func testLoadMissingFile() {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        #expect(ConversationStore(fileURL: fileURL(in: directory)).load().isEmpty)
    }

    @Test("Loading a corrupt file returns no entries")
    func testLoadCorruptFile() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ConversationStore(fileURL: fileURL(in: directory))

        try write(Data("{\"version\": 1, \"messages\": [{".utf8), to: store.fileURL)
        #expect(store.load().isEmpty)

        // A damaged file must not stop later chats from being saved.
        store.save([prompt("p1"), response("r1")])
        #expect(store.load().map(\.id) == ["p1", "r1"])
    }

    @Test("Only the current file version is loaded")
    func testLoadChecksVersion() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ConversationStore(fileURL: fileURL(in: directory))
        var conversation = StoredConversation(
            version: StoredConversation.currentVersion,
            messages: [
                StoredMessage(id: "p1", role: .user, text: "hello"),
                StoredMessage(id: "r1", role: .assistant, text: "world")
            ]
        )

        // Shows that the version alone decides the outcome below.
        try write(JSONEncoder().encode(conversation), to: store.fileURL)
        #expect(store.load().map(\.id) == ["p1", "r1"])

        conversation.version = StoredConversation.currentVersion + 1
        try write(JSONEncoder().encode(conversation), to: store.fileURL)
        #expect(store.load().isEmpty)
    }

    // MARK: - Delete

    @Test("Deleting removes the file")
    func testDelete() {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ConversationStore(fileURL: fileURL(in: directory))
        store.save([prompt("p1"), response("r1")])
        #expect(FileManager.default.fileExists(atPath: store.fileURL.path))

        store.delete()

        #expect(!FileManager.default.fileExists(atPath: store.fileURL.path))
        #expect(store.load().isEmpty)
    }

    @Test("Deleting a missing file is harmless")
    func testDeleteMissingFile() {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ConversationStore(fileURL: fileURL(in: directory))

        store.delete()

        store.save([prompt("p1"), response("r1")])
        #expect(store.load().map(\.id) == ["p1", "r1"])
    }

    // MARK: - Backup

    @Test("The conversation directory is excluded from backup")
    func testDirectoryIsExcludedFromBackup() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ConversationStore(fileURL: fileURL(in: directory))

        // Saving twice covers the atomic replacement of an existing file.
        store.save([prompt("p1"), response("r1")])
        store.save([prompt("p2"), response("r2")])

        #expect(FileManager.default.fileExists(atPath: store.fileURL.path))

        // A fresh URL, so no cached resource values are read.
        let saved = URL(fileURLWithPath: store.fileURL.deletingLastPathComponent().path, isDirectory: true)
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

    // MARK: - Ownership

    @Test("Only the first owner can claim the store")
    func testClaimIsExclusive() {
        let directory = makeDirectory()
        let store = ConversationStore(fileURL: fileURL(in: directory))
        let first = Owner()
        let second = Owner()
        #expect(!store.isOwned(by: first))

        #expect(store.claim(for: first))
        #expect(store.claim(for: first))
        #expect(!store.claim(for: second))

        #expect(store.isOwned(by: first))
        #expect(!store.isOwned(by: second))
        withExtendedLifetime(first) {}
    }

    /// Claims in its own scope and without `#expect`, so nothing here can keep
    /// the owner alive after returning.
    private func claimWithTemporaryOwner(_ store: ConversationStore) -> (claimed: Bool, isReleased: () -> Bool) {
        let owner = Owner()
        let claimed = store.claim(for: owner)
        return (claimed, { [weak owner] in owner == nil })
    }

    @Test("A released owner frees the store for the next one")
    func testReleasedOwnerFreesStore() {
        let directory = makeDirectory()
        let store = ConversationStore(fileURL: fileURL(in: directory))

        let temporary = claimWithTemporaryOwner(store)
        #expect(temporary.claimed)
        #expect(temporary.isReleased(), "The store must not keep its owner alive")

        let next = Owner()
        #expect(!store.isOwned(by: next))
        #expect(store.claim(for: next))
        #expect(store.isOwned(by: next))
        withExtendedLifetime(next) {}
    }
}
