//
//  SidebarChatsTests.swift
//  PrysmTests
//
//  Testing which saved chats the sidebar lists
//

import Testing
import Foundation
import FoundationModels
@testable import Prysm

@MainActor
struct SidebarChatsTests {

    private final class Window: ChatOwner {
        func openChatWasDeleted() {}
    }

    /// Saves a chat for `window`, which then has it open.
    private func save(_ question: String, as id: UUID = UUID(), to library: ChatLibrary, for window: Window) -> UUID {
        library.save([
            StoredMessage(id: "p-\(question)", role: .user, text: question).entry,
            StoredMessage(id: "r-\(question)", role: .assistant, text: "Answer").entry
        ], as: id, for: window)
        return id
    }

    /// Saves chats named "Chat 1", "Chat 2" and so on, oldest first, and leaves them all closed.
    private func addChats(_ count: Int, to library: ChatLibrary) -> [UUID] {
        let window = Window()
        let ids = (0..<count).map { save("Chat \($0 + 1)", to: library, for: window) }
        library.releaseClaims(of: window)
        return ids
    }

    @Test("Without saved chats there are no rows, even with an unsaved chat open")
    func testEmptyLibrary() {
        let library = ChatLibrary()
        let window = Window()
        let unsaved = UUID()
        #expect(library.claim(unsaved, for: window))

        #expect(SidebarChats(library: library, openChatID: unsaved, owner: window).rows.isEmpty)
    }

    @Test("Chats are listed newest first with their titles")
    func testNewestFirst() {
        let library = ChatLibrary()
        let window = Window()
        let ids = addChats(3, to: library)

        let rows = SidebarChats(library: library, openChatID: UUID(), owner: window).rows

        #expect(rows.map(\.id) == ids.reversed())
        #expect(rows.map(\.title) == ["Chat 3", "Chat 2", "Chat 1"])
        #expect(rows.allSatisfy { !$0.isOpenNow && !$0.isOpenElsewhere })
    }

    @Test("Only the newest chats are listed")
    func testLimit() {
        let library = ChatLibrary()
        let window = Window()
        let ids = addChats(SidebarChats.defaultLimit + 2, to: library)

        let rows = SidebarChats(library: library, openChatID: UUID(), owner: window).rows

        #expect(rows.map(\.id) == Array(ids.reversed().prefix(SidebarChats.defaultLimit)))
    }

    @Test("The open chat is flagged and keeps its place")
    func testOpenChatAmongNewest() {
        let library = ChatLibrary()
        let window = Window()
        let ids = addChats(3, to: library)
        #expect(library.claim(ids[1], for: window))

        let rows = SidebarChats(library: library, openChatID: ids[1], owner: window).rows

        #expect(rows.map(\.id) == ids.reversed())
        #expect(rows.map(\.isOpenNow) == [false, true, false])
        #expect(rows.allSatisfy { !$0.isOpenElsewhere })
    }

    @Test("An open chat older than the newest ones takes the last place")
    func testOldOpenChatIsIncluded() {
        let library = ChatLibrary()
        let window = Window()
        let ids = addChats(5, to: library)
        #expect(library.claim(ids[0], for: window))

        let rows = SidebarChats(library: library, openChatID: ids[0], owner: window, limit: 3).rows

        #expect(rows.map(\.id) == [ids[4], ids[3], ids[0]])
        #expect(rows.map(\.isOpenNow) == [false, false, true])
    }

    @Test("An open chat that is the last of the newest ones is not listed twice")
    func testOpenChatAtTheLimit() {
        let library = ChatLibrary()
        let window = Window()
        let ids = addChats(4, to: library)
        #expect(library.claim(ids[1], for: window))

        let rows = SidebarChats(library: library, openChatID: ids[1], owner: window, limit: 3).rows

        #expect(rows.map(\.id) == [ids[3], ids[2], ids[1]])
        #expect(rows.map(\.isOpenNow) == [false, false, true])
    }

    @Test("A limit below one lists nothing, even with a saved chat open", arguments: [0, -1])
    func testLimitBelowOne(limit: Int) {
        let library = ChatLibrary()
        let window = Window()
        let open = save("Open", to: library, for: window)

        #expect(SidebarChats(library: library, openChatID: open, owner: window, limit: limit).rows.isEmpty)
    }

    @Test("A chat another window has open is flagged only for this window")
    func testOpenElsewhere() {
        let library = ChatLibrary()
        let window = Window()
        let other = Window()
        let own = save("Mine", to: library, for: window)
        let theirs = save("Theirs", to: library, for: other)

        let rows = SidebarChats(library: library, openChatID: own, owner: window).rows
        #expect(rows.map(\.id) == [theirs, own])
        #expect(rows.map(\.isOpenElsewhere) == [true, false])
        #expect(rows.map(\.isOpenNow) == [false, true])

        let otherRows = SidebarChats(library: library, openChatID: theirs, owner: other).rows
        #expect(otherRows.map(\.isOpenElsewhere) == [false, true])
        #expect(otherRows.map(\.isOpenNow) == [true, false])
        // The library holds windows weakly
        withExtendedLifetime((window, other)) {}
    }

    @Test("A deleted chat disappears, and deleting all chats leaves no rows")
    func testDeletedChats() {
        let library = ChatLibrary()
        let window = Window()
        let ids = addChats(3, to: library)

        #expect(library.delete(ids[1], for: window))
        #expect(SidebarChats(library: library, openChatID: ids[1], owner: window).rows.map(\.id) == [ids[2], ids[0]])

        #expect(library.deleteAll())
        #expect(SidebarChats(library: library, openChatID: UUID(), owner: window).rows.isEmpty)
    }

    @Test("A renamed chat is listed under its new name")
    func testRenamedChat() {
        let library = ChatLibrary()
        let window = Window()
        let ids = addChats(2, to: library)

        library.rename(ids[0], to: "Zebra", for: window)

        let rows = SidebarChats(library: library, openChatID: UUID(), owner: window).rows
        #expect(rows.map(\.title) == ["Chat 2", "Zebra"])
    }
}
