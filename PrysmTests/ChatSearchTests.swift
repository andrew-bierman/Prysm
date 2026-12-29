//
//  ChatSearchTests.swift
//  PrysmTests
//
//  Testing which chats a search finds and the passages it shows
//

import Testing
import Foundation
import FoundationModels
@testable import Prysm

@MainActor
struct ChatSearchTests {

    private func makeChat(title: String? = nil, _ texts: String...) -> StoredChat {
        var chat = StoredChat(
            id: UUID(),
            created: Date(timeIntervalSince1970: 1_700_000_000),
            messages: texts.enumerated().map { index, text in
                StoredMessage(id: "\(index)", role: index.isMultiple(of: 2) ? .user : .assistant, text: text)
            }
        )
        if let title {
            chat.title = title
        }
        return chat
    }

    /// The passage found in a chat named "Title" whose only message is `text`.
    private func snippet(for query: String, in text: String) throws -> String? {
        let results = ChatSearch.results(for: query, in: [makeChat(title: "Title", text)])
        #expect(results.count == 1)
        return try #require(results.first).snippet
    }

    // MARK: - Matching

    @Test("A match in the title alone has no passage")
    func testTitleOnly() {
        let chat = makeChat(title: "Weekend", "Dinner ideas", "Pasta with pesto")

        #expect(ChatSearch.results(for: "weekend", in: [chat]) == [ChatSearchResult(chatID: chat.id, snippet: nil)])
    }

    @Test("A match in an old answer shows that answer, and the first match wins")
    func testMessageMatch() {
        let chat = makeChat(
            "What is Prysm?",
            "A chat app.",
            "Does it need an account?",
            "No account, API key or server is required.",
            "So there is no API key?",
            "Correct."
        )

        #expect(ChatSearch.results(for: "api key", in: [chat]) == [
            ChatSearchResult(chatID: chat.id, snippet: "No account, API key or server is required.")
        ])
    }

    @Test("Case, accents and surrounding spaces are ignored, and the passage keeps its accents")
    func testAccents() throws {
        #expect(try snippet(for: "cafe", in: "Try the Café Lumière.") == "Try the Café Lumière.")
        #expect(try snippet(for: " LUMIERE\n", in: "Try the Café Lumière.") == "Try the Café Lumière.")
        #expect(try snippet(for: "café", in: "Any cafe will do") == "Any cafe will do")
    }

    @Test("Blank text finds nothing", arguments: ["", " ", " \n\t"])
    func testBlank(query: String) {
        #expect(ChatSearch.results(for: query, in: [makeChat("A question", "An answer")]).isEmpty)
    }

    @Test("Results keep the given order and leave out chats that do not match")
    func testOrder() {
        let first = makeChat("Pasta", "With pesto")
        let other = makeChat("Coffee", "With milk")
        let last = makeChat("Pizza", "Also with pesto")

        #expect(ChatSearch.results(for: "pesto", in: [first, other, last]).map(\.chatID) == [first.id, last.id])
        #expect(ChatSearch.results(for: "pesto", in: [last, other, first]).map(\.chatID) == [last.id, first.id])
        #expect(ChatSearch.results(for: "sushi", in: [first, other, last]).isEmpty)
        #expect(ChatSearch.results(for: "pesto", in: []).isEmpty)
    }

    @Test("A chat that matches in its title and its messages is found once")
    func testTitleAndMessage() {
        let chat = makeChat(title: "Pesto", "Dinner ideas", "Pasta with pesto", "More pesto")

        #expect(ChatSearch.results(for: "pesto", in: [chat]) == [
            ChatSearchResult(chatID: chat.id, snippet: "Pasta with pesto")
        ])
    }

    @Test("A first message that is also the title is not repeated as the passage")
    func testPassageDiffersFromTitle() {
        let named = makeChat("What is Prysm?", "A chat app.")
        let answered = makeChat("What is Prysm?", "Prysm is a chat app.")

        #expect(ChatSearch.results(for: "prysm", in: [named, answered]) == [
            ChatSearchResult(chatID: named.id, snippet: nil),
            ChatSearchResult(chatID: answered.id, snippet: "Prysm is a chat app.")
        ])
    }

    @Test("Search finds the same chats as the library")
    func testSameRulesAsLibrary() {
        let library = ChatLibrary()
        for (number, text) in ["Try the Café Lumière.", "Pasta\nwith  pesto", "مرحبا بالعالم"].enumerated() {
            library.save(
                [StoredMessage(id: "\(number)", role: .user, text: text).entry],
                as: UUID(),
                for: Window()
            )
        }

        for query in ["cafe", "PESTO", " e ", "with pesto", "with  pesto", "مرحبا", "sushi", "", " \n"] {
            #expect(
                ChatSearch.results(for: query, in: library.chats).map(\.chatID)
                    == library.chats(matching: query).map(\.id),
                "\(query)"
            )
        }
    }

    private final class Window: ChatOwner {
        func openChatWasDeleted() { }
    }

    // MARK: - Passages

    @Test("A long message is shortened on the sides that are cut")
    func testEllipses() throws {
        let long = String(repeating: "x", count: 200)

        #expect(try snippet(for: "needle", in: "\(long)needle\(long)")
            == "…\(long.prefix(30))needle\(long.prefix(84))…")
        #expect(try snippet(for: "needle", in: "needle\(long)") == "needle\(long.prefix(114))…")
        #expect(try snippet(for: "needle", in: "\(long)needle") == "…\(long.prefix(30))needle")
    }

    @Test("A message that just fits is not shortened")
    func testExactLength() throws {
        let long = String(repeating: "x", count: 200)
        let fitting = "\(long.prefix(30))needle\(long.prefix(84))"

        #expect(try snippet(for: "needle", in: fitting) == fitting)
        #expect(try snippet(for: "needle", in: "\(fitting)\n\n") == fitting)
        #expect(try snippet(for: "needle", in: "\(fitting)x") == "\(fitting)…")
        #expect(try snippet(for: "needle", in: "x\(fitting)") == "…\(fitting)")
    }

    @Test("A cut leaves no space next to the ellipsis")
    func testNoSpaceAtCut() throws {
        // The cuts fall right before the 29 and right after the 83 characters
        let before = String(repeating: "a", count: 29)
        let after = String(repeating: "b", count: 83)

        #expect(try snippet(for: "needle", in: "Before \(before)needle\(after) after")
            == "…\(before)needle\(after)…")
    }

    @Test("Emoji and combined characters are never split", arguments: ["👩‍👩‍👧‍👦", "🇳🇱", "👍🏽", "o\u{302}\u{323}"])
    func testWholeCharacters(character: String) throws {
        try #require(character.count == 1)
        let long = String(repeating: character, count: 200)

        let found = try #require(try snippet(for: "needle", in: "\(long)needle\(long)"))

        #expect(found == "…\(long.prefix(30))needle\(long.prefix(84))…")
    }

    @Test("A match inside an emoji shows the whole emoji")
    func testMatchInsideCharacter() {
        // Whether Foundation finds one person of a family is up to the system
        let results = ChatSearch.results(for: "👧", in: [makeChat(title: "Title", "Our 👩‍👩‍👧‍👦 photo")])

        #expect(results.allSatisfy { $0.snippet == "Our 👩‍👩‍👧‍👦 photo" })
    }

    @Test("Line breaks and repeated spaces become one space")
    func testOneLine() throws {
        #expect(try snippet(for: "pesto", in: "\n  Pasta\r\n\r\nwith\t pesto \n\n and   cheese\n")
            == "Pasta with pesto and cheese")
        #expect(try snippet(for: "with  pesto", in: "Pasta with  pesto") == "Pasta with pesto")
    }

    @Test("Right-to-left text is kept as it is")
    func testRightToLeft() throws {
        #expect(try snippet(for: "العالم", in: "مرحبا أيها\nالعالم الجميل") == "مرحبا أيها العالم الجميل")
    }

    @Test("A very long search text does not make the passage longer")
    func testLongQuery() throws {
        let long = String(repeating: "x", count: 200)

        #expect(try snippet(for: long, in: long) == "\(long.prefix(120))…")
    }

    // MARK: - In the background

    @Test("Searching in the background finds the same results")
    func testBackground() async {
        let chats = [makeChat("Pasta", "With pesto"), makeChat("Coffee", "With milk")]

        #expect(await ChatSearch.resultsInBackground(for: "pesto", in: chats) == ChatSearch.results(for: "pesto", in: chats))
        #expect(await ChatSearch.resultsInBackground(for: "sushi", in: chats) == [])
        #expect(await ChatSearch.resultsInBackground(for: " ", in: chats) == [])
    }

    @Test("A cancelled search has no results to show")
    func testCancelled() async {
        let chats = [makeChat("Pasta", "With pesto")]
        let task = Task {
            while !Task.isCancelled {
                await Task.yield()
            }
            return await ChatSearch.resultsInBackground(for: "pesto", in: chats)
        }
        task.cancel()

        #expect(await task.value == nil)
    }
}
