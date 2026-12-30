//
//  ChatLibraryTests.swift
//  PrysmTests
//
//  Testing the list of saved chats that all windows share
//

import Testing
import Foundation
import FoundationModels
@testable import Prysm

@MainActor
struct ChatLibraryTests {

    private final class Window: ChatOwner {
        var deletionCount = 0

        func openChatWasDeleted() {
            deletionCount += 1
        }
    }

    private func makeStore() -> ConversationStore {
        ConversationStore(directory: FileManager.default.temporaryDirectory
            .appendingPathComponent("PrysmTests.ChatLibrary.\(UUID().uuidString)", isDirectory: true))
    }

    private func remove(_ store: ConversationStore) {
        try? FileManager.default.removeItem(at: store.directory)
    }

    private func exchange(_ number: Int, _ question: String = "Question", _ answer: String = "Answer") -> [Transcript.Entry] {
        [
            StoredMessage(id: "p\(number)", role: .user, text: question).entry,
            StoredMessage(id: "r\(number)", role: .assistant, text: answer).entry
        ]
    }

    /// Saves a chat from a window that is closed again.
    private func add(_ entries: [Transcript.Entry], to library: ChatLibrary) -> UUID {
        let id = UUID()
        let window = Window()
        library.save(entries, as: id, for: window)
        library.releaseClaims(of: window)
        return id
    }

    // MARK: - Loading

    @Test("All chats load newest first, and loading again changes nothing")
    func testLoadAll() async {
        let store = makeStore()
        defer { remove(store) }
        let saved = ChatLibrary(store: store)
        let older = add(exchange(1), to: saved)
        let newer = add(exchange(2), to: saved)

        let library = ChatLibrary(store: store)
        #expect(!library.hasLoadedAll)
        await library.loadAll()

        #expect(library.hasLoadedAll)
        #expect(library.chats.map(\.id) == [newer, older])
        #expect(library.chats == saved.chats)
        await library.loadAll()
        #expect(library.chats.count == 2)
    }

    @Test("A chat used while the others load is not replaced, repeated or brought back")
    func testChangesDuringLoad() async {
        let store = makeStore()
        defer { remove(store) }
        let saved = ChatLibrary(store: store)
        let kept = add(exchange(1), to: saved)
        let deleted = add(exchange(2), to: saved)
        let library = ChatLibrary(store: store)
        let window = Window()
        library.setOpenChat(kept)
        #expect(library.restoreLastChat(for: window)?.id == kept)
        let oldCopies = store.loadAllChats()
        #expect(oldCopies.count == 2)

        library.save(exchange(1) + exchange(3), as: kept, for: window)
        library.delete(deleted, for: window)
        // What loading finds when it read the files before those changes
        for copy in oldCopies {
            #expect(store.save(copy))
        }
        await library.loadAll()

        #expect(library.chats.map(\.id) == [kept])
        #expect(library.chat(kept)?.messages.map(\.id) == ["p1", "r1", "p3", "r3"])
    }

    @Test("Without a store, chats last as long as the library")
    func testInMemory() {
        let library = ChatLibrary()
        #expect(library.hasLoadedAll)

        let id = add(exchange(1), to: library)

        #expect(library.chats.map(\.id) == [id])
        library.deleteAll()
        #expect(library.chats.isEmpty)
    }

    // MARK: - Restoring the open chat

    @Test("A fresh library restores the saved open chat and records it as open")
    func testRestoreLastChat() throws {
        let store = makeStore()
        defer { remove(store) }
        let saved = ChatLibrary(store: store)
        let id = add(exchange(1), to: saved)

        let library = ChatLibrary(store: store)
        let window = Window()
        let other = Window()
        let chat = try #require(library.restoreLastChat(for: window))

        #expect(chat.id == id)
        #expect(chat.messages.map(\.id) == ["p1", "r1"])
        #expect(library.chats.map(\.id) == [id])
        #expect(library.isOpenElsewhere(id, for: other))
        #expect(store.loadOpenChatID() == id)
        withExtendedLifetime((window, other)) {}
    }

    @Test("Restoring does not take a chat another window has open")
    func testRestoreLastChatDoesNotStealClaimedChat() {
        let store = makeStore()
        defer { remove(store) }
        let library = ChatLibrary(store: store)
        let first = Window()
        let second = Window()
        let id = UUID()
        library.save(exchange(1), as: id, for: first)

        #expect(library.restoreLastChat(for: second) == nil)
        #expect(library.isOpenElsewhere(id, for: second))
        #expect(!library.isOpenElsewhere(id, for: first))
        #expect(store.loadOpenChatID() == id)
        library.save(exchange(1) + exchange(2), as: id, for: first)
        #expect(store.loadChat(id)?.messages.map(\.id) == ["p1", "r1", "p2", "r2"])
        withExtendedLifetime((first, second)) {}
    }

    @Test("Restoring returns nil for a missing or corrupt open-chat file", arguments: ["missing", "corrupt"])
    func testRestoreLastChatWithBadOpenChatFile(kind: String) throws {
        let store = makeStore()
        defer { remove(store) }
        let library = ChatLibrary(store: store)
        _ = add(exchange(1), to: library)
        let openChatURL = store.directory.appendingPathComponent("open-chat.json", isDirectory: false)
        if kind == "missing" {
            try FileManager.default.removeItem(at: openChatURL)
        } else {
            try Data("not a list of chat ids".utf8).write(to: openChatURL)
        }

        let relaunched = ChatLibrary(store: store)
        let window = Window()
        #expect(relaunched.restoreLastChat(for: window) == nil)
        #expect(relaunched.chats.isEmpty)
    }

    @Test("An earlier-version conversation is imported once on launch and saved as the open chat")
    func testRestoreImportsEarlierChat() throws {
        let store = makeStore()
        defer { remove(store) }
        try FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
        let conversation = StoredConversation(version: 1, messages: [
            StoredMessage(id: "p1", role: .user, text: "Question"),
            StoredMessage(id: "r1", role: .assistant, text: "Answer")
        ])
        try JSONEncoder().encode(conversation).write(to: store.earlierChatURL)

        let library = ChatLibrary(store: store)
        let window = Window()
        let chat = try #require(library.restoreLastChat(for: window))

        #expect(chat.id == ConversationStore.importedChatID)
        #expect(chat.messages == conversation.messages)
        #expect(library.chats == [chat])
        #expect(!FileManager.default.fileExists(atPath: store.earlierChatURL.path))
        #expect(store.importEarlierChat() == nil)
        #expect(store.loadOpenChatID() == chat.id)
        #expect(store.loadAllChats() == [chat])

        // The next launch opens the same chat instead of importing a second copy.
        library.releaseClaims(of: window)
        let relaunched = ChatLibrary(store: store)
        let nextWindow = Window()
        #expect(relaunched.restoreLastChat(for: nextWindow)?.id == chat.id)
        #expect(store.loadAllChats().map(\.id) == [chat.id])
        withExtendedLifetime((window, nextWindow)) {}
    }

    // MARK: - Saving

    @Test("Saving updates the date only when the messages changed")
    func testSaveUnchanged() throws {
        let library = ChatLibrary()
        let window = Window()
        let id = UUID()
        library.save(exchange(1), as: id, for: window)
        let first = try #require(library.chat(id))
        #expect(first.title == "Question")

        library.save(exchange(1), as: id, for: window)
        #expect(library.chat(id) == first)

        library.save(exchange(1) + exchange(2), as: id, for: window)
        #expect(try #require(library.chat(id)).updated > first.updated)
    }

    @Test("A chat without messages is never saved")
    func testEmptyChatIsNotSaved() {
        let store = makeStore()
        defer { remove(store) }
        let library = ChatLibrary(store: store)

        library.save([], as: UUID(), for: Window())

        #expect(library.chats.isEmpty)
        #expect(store.loadAllChats().isEmpty)
    }

    @Test("Saving a deleted chat does nothing")
    func testSaveAfterDelete() {
        let store = makeStore()
        defer { remove(store) }
        let library = ChatLibrary(store: store)
        let window = Window()
        let id = UUID()
        library.save(exchange(1), as: id, for: window)

        #expect(library.delete(id, for: window))
        library.save(exchange(1) + exchange(2), as: id, for: window)

        #expect(library.chats.isEmpty)
        #expect(store.loadAllChats().isEmpty)
    }

    @Test("Messages that could not be written are written with the next save")
    func testFailedWriteIsRetried() throws {
        let store = makeStore()
        defer { remove(store) }
        let library = ChatLibrary(store: store)
        let window = Window()
        let id = UUID()
        // A file where the directory should be makes the first write fail
        try Data("in the way".utf8).write(to: store.directory)

        library.save(exchange(1), as: id, for: window)
        #expect(library.chat(id) != nil)
        #expect(store.loadChat(id) == nil)

        try FileManager.default.removeItem(at: store.directory)
        library.save(exchange(1), as: id, for: window)
        #expect(store.loadChat(id)?.messages.map(\.id) == ["p1", "r1"])
    }

    @Test("A chat that could not be written is saved later, even after it was left", arguments: [true, false])
    func testFailedWriteIsRetriedFromAnotherChat(savesAnotherChat: Bool) throws {
        let store = makeStore()
        defer { remove(store) }
        let library = ChatLibrary(store: store)
        try Data("in the way".utf8).write(to: store.directory)
        let left = add(exchange(1), to: library)
        #expect(library.hasUnsavedChanges)
        library.saveUnwrittenChats()
        #expect(library.hasUnsavedChanges)

        try FileManager.default.removeItem(at: store.directory)
        if savesAnotherChat {
            _ = add(exchange(2), to: library)
        } else {
            library.saveUnwrittenChats()
        }

        #expect(store.loadChat(left)?.messages.map(\.id) == ["p1", "r1"])
        #expect(!library.hasUnsavedChanges)
    }

    @Test("A chat that could not be deleted is reported, stays listed and can still be saved")
    func testFailedDelete() throws {
        let store = makeStore()
        defer { remove(store) }
        let library = ChatLibrary(store: store)
        let window = Window()
        let id = UUID()
        library.save(exchange(1), as: id, for: window)
        let chatsDirectory = store.fileURL(for: id).deletingLastPathComponent().path
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: chatsDirectory)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: chatsDirectory) }

        #expect(!library.delete(id, for: window))
        #expect(library.chats.map(\.id) == [id])
        #expect(!library.deleteAll())
        #expect(library.chats.map(\.id) == [id])
        #expect(window.deletionCount == 1)

        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: chatsDirectory)
        library.save(exchange(1) + exchange(2), as: id, for: window)
        #expect(store.loadChat(id)?.messages.count == 4)
        #expect(library.deleteAll())
        #expect(store.loadAllChats().isEmpty)
    }

    // MARK: - Renaming

    @Test("A new name survives more messages and a relaunch, and blank names are ignored")
    func testRename() {
        let store = makeStore()
        defer { remove(store) }
        let library = ChatLibrary(store: store)
        let window = Window()
        let id = UUID()
        library.save(exchange(1), as: id, for: window)

        library.rename(id, to: "  Pasta plans ", for: window)
        library.rename(id, to: " \n", for: window)
        library.save(exchange(1) + exchange(2), as: id, for: window)

        #expect(library.chat(id)?.title == "Pasta plans")
        #expect(store.loadChat(id)?.title == "Pasta plans")
        #expect(store.loadChat(id)?.messages.count == 4)
    }

    // MARK: - Search

    @Test("Search finds titles and message text, ignoring case and accents")
    func testSearch() {
        let library = ChatLibrary()
        let coffee = add(exchange(1, "Where to meet?", "Try the Café Lumière."), to: library)
        let pasta = add(exchange(2, "Dinner ideas", "Pasta with pesto"), to: library)
        library.rename(pasta, to: "Weekend", for: Window())

        #expect(library.chats(matching: "weekend").map(\.id) == [pasta])
        #expect(library.chats(matching: "PESTO").map(\.id) == [pasta])
        #expect(library.chats(matching: "cafe").map(\.id) == [coffee])
        #expect(library.chats(matching: " lumiere ").map(\.id) == [coffee])
        #expect(library.chats(matching: "e").map(\.id) == [pasta, coffee])
        #expect(library.chats(matching: "sushi").isEmpty)
        #expect(library.chats(matching: "").isEmpty)
        #expect(library.chats(matching: " \n").isEmpty)
    }

    @Test("Search index invalidates after rename, message update, and delete")
    func testSearchIndexInvalidationAndLookupConsistency() {
        let library = ChatLibrary()
        let window = Window()
        let id = UUID()
        library.save(exchange(1, "Morning notes", "Brew some matcha"), as: id, for: window)

        // Prime search cache
        #expect(library.chats(matching: "matcha").map(\.id) == [id])
        #expect(library.chats(matching: "espresso").isEmpty)
        #expect(library.chat(id)?.title == "Morning notes")

        // Rename updates both O(1) lookup and search cache
        library.rename(id, to: "Café Itinerary", for: window)
        #expect(library.chat(id)?.title == "Café Itinerary")
        #expect(library.chats(matching: "cafe").map(\.id) == [id])
        #expect(library.chats(matching: "morning").map(\.id) == [id]) // still in message text

        // Saving new messages refreshes search cache
        library.save(
            exchange(1, "Morning notes", "Brew some matcha") + exchange(2, "Afternoon", "Try espresso tonic"),
            as: id,
            for: window
        )
        #expect(library.chats(matching: "espresso").map(\.id) == [id])
        #expect(library.chat(id)?.messages.count == 4)

        // Deleting removes from both O(1) lookup and search results
        #expect(library.delete(id, for: window))
        #expect(library.chat(id) == nil)
        #expect(library.chats(matching: "espresso").isEmpty)
        #expect(library.chats(matching: "cafe").isEmpty)
    }

    @Test("Ordered insert keeps chats sorted newest first across loadAll and out-of-order updates")
    func testOrderedInsertAndIndexSync() async {
        let store = makeStore()
        defer { remove(store) }
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        let oldest = StoredChat(id: UUID(), created: base, messages: [StoredMessage(id: "m1", role: .user, text: "Oldest")])
        let middle = StoredChat(id: UUID(), created: base.addingTimeInterval(100), messages: [StoredMessage(id: "m2", role: .user, text: "Middle")])
        let newest = StoredChat(id: UUID(), created: base.addingTimeInterval(200), messages: [StoredMessage(id: "m3", role: .user, text: "Newest")])
        #expect(store.save(oldest))
        #expect(store.save(middle))
        #expect(store.save(newest))

        let library = ChatLibrary(store: store)
        await library.loadAll()

        #expect(library.chats.map(\.id) == [newest.id, middle.id, oldest.id])
        #expect(library.chat(oldest.id)?.id == oldest.id)
        #expect(library.chat(middle.id)?.id == middle.id)
        #expect(library.chat(newest.id)?.id == newest.id)

        // Renaming middle keeps its updated timestamp in the middle (not bumped to top)
        let window = Window()
        library.rename(middle.id, to: "Renamed Middle", for: window)
        #expect(library.chats.map(\.id) == [newest.id, middle.id, oldest.id])
        #expect(library.chat(middle.id)?.title == "Renamed Middle")

        // Saving a new reply in oldest moves it to the front
        library.save(exchange(10, "Fresh turn", "Latest reply"), as: oldest.id, for: window)
        #expect(library.chats.first?.id == oldest.id)
        #expect(library.chat(oldest.id)?.messages.count == 2)
    }

    // MARK: - Day sections

    @Test("Chats are grouped by the day they last changed, in the given order")
    func testDaySections() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        let midnight = Date(timeIntervalSince1970: 1_700_006_400)
        let chats = [60.0, 0, -1, -90_000].map { offset in
            StoredChat(id: UUID(), created: midnight.addingTimeInterval(offset), messages: [])
        }

        let sections = ChatDaySection.sections(for: chats, calendar: calendar)

        #expect(sections.map(\.chats) == [[chats[0], chats[1]], [chats[2]], [chats[3]]])
        #expect(sections.first?.day == midnight)
        #expect(ChatDaySection.sections(for: []).isEmpty)
    }

    // MARK: - Windows

    @Test("Another window cannot claim, change or delete an open chat")
    func testOwnership() {
        let store = makeStore()
        defer { remove(store) }
        let library = ChatLibrary(store: store)
        let first = Window()
        let second = Window()
        let id = UUID()
        library.save(exchange(1), as: id, for: first)

        #expect(library.isOpenElsewhere(id, for: second))
        #expect(!library.isOpenElsewhere(id, for: first))
        #expect(!library.claim(id, for: second))
        library.save(exchange(2), as: id, for: second)
        library.rename(id, to: "Taken", for: second)
        #expect(!library.delete(id, for: second))
        #expect(store.loadChat(id)?.messages.map(\.id) == ["p1", "r1"])
        #expect(store.loadChat(id)?.title == "Question")

        library.releaseClaims(of: first)
        #expect(library.claim(id, for: second))
        #expect(library.isOpenElsewhere(id, for: first))
        withExtendedLifetime((first, second)) {}
    }

    /// Claims in its own scope and without `#expect`, so nothing here can keep
    /// the window alive after returning.
    private func claimWithTemporaryWindow(_ id: UUID, in library: ChatLibrary) -> (claimed: Bool, isReleased: () -> Bool) {
        let window = Window()
        let claimed = library.claim(id, for: window)
        return (claimed, { [weak window] in window == nil })
    }

    @Test("Closing a window frees its chat")
    func testClosedWindowFreesChat() {
        let library = ChatLibrary()
        let id = add(exchange(1), to: library)

        let closed = claimWithTemporaryWindow(id, in: library)
        #expect(closed.claimed)
        #expect(closed.isReleased(), "The library must not keep a window alive")

        let next = Window()
        #expect(!library.isOpenElsewhere(id, for: next))
        #expect(library.claim(id, for: next))
        withExtendedLifetime(next) {}
    }

    // MARK: - Deleting all

    @Test("Deleting all chats empties every window and keeps unreadable files")
    func testDeleteAll() throws {
        let store = makeStore()
        defer { remove(store) }
        let library = ChatLibrary(store: store)
        let first = Window()
        let second = Window()
        let openID = UUID()
        let unansweredID = UUID()
        library.save(exchange(1), as: openID, for: first)
        #expect(library.claim(unansweredID, for: second))
        _ = add(exchange(2), to: library)
        let damaged = store.fileURL(for: UUID())
        try Data("damaged".utf8).write(to: damaged)

        library.deleteAll()

        #expect(library.chats.isEmpty)
        #expect(first.deletionCount == 1)
        #expect(second.deletionCount == 1)
        #expect(store.loadAllChats().isEmpty)
        #expect(store.loadOpenChatID() == nil)
        #expect(try Data(contentsOf: damaged) == Data("damaged".utf8))

        // Late saves cannot bring either chat back.
        library.save(exchange(1), as: openID, for: first)
        library.save(exchange(3), as: unansweredID, for: second)
        #expect(library.chats.isEmpty)
        #expect(store.loadAllChats().isEmpty)
    }
}
