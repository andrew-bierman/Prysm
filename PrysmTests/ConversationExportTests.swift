//
//  ConversationExportTests.swift
//  PrysmTests
//
//  Testing the files and text that sharing a chat produces
//

import Testing
import CoreTransferable
import Foundation
import UniformTypeIdentifiers
@testable import Prysm

@MainActor
struct ConversationExportTests {

    private func makeExport(title: String? = nil, _ messages: (StoredMessage.Role, String)...) -> ConversationExport {
        var chat = StoredChat(
            id: UUID(),
            created: Date(timeIntervalSince1970: 1_700_000_000),
            messages: messages.enumerated().map { StoredMessage(id: "\($0)", role: $1.0, text: $1.1) }
        )
        if let title {
            chat.title = title
        }
        return ConversationExport(chat: chat)
    }

    private let date = Date(timeIntervalSince1970: 1_700_000_000).formatted(date: .long, time: .shortened)

    @Test("Markdown and plain text hold the title, date, speakers and every message unchanged")
    func testContents() {
        let code = "Try 👩‍👩‍👧‍👦:\n```swift\nlet x = 1\n```\nDone"
        let export = makeExport((.user, "مرحبا، كيف؟"), (.assistant, code), (.user, "# Thanks"))

        #expect(export.markdown == """
        # مرحبا، كيف؟

        \(date)

        **You**

        مرحبا، كيف؟

        **Prysm**

        \(code)

        **You**

        # Thanks

        """)
        #expect(export.plainText == """
        مرحبا، كيف؟
        \(date)

        You:
        مرحبا، كيف؟

        Prysm:
        \(code)

        You:
        # Thanks

        """)
    }

    @Test("Sharing sends the Markdown file, and plain text to apps that take only text")
    func testTransfer() async throws {
        let export = makeExport((.user, "Hi 👋"), (.assistant, "- One"))
        let markdownType = try #require(UTType("net.daringfireball.markdown"))

        #expect(try await export.exported(as: markdownType) == Data(export.markdown.utf8))
        #expect(try await export.exported(as: .utf8PlainText) == Data(export.plainText.utf8))
    }

    @Test("A code block that was cut off does not take in later messages")
    func testOpenCodeFence() {
        let export = makeExport((.user, "Code?"), (.assistant, "```\nlet x"), (.user, "More"))

        #expect(export.markdown.contains("```\nlet x\n```\n\n**You**\n\nMore"))
        #expect(!export.plainText.contains("let x\n```"), "Plain text has no code blocks to close")
    }

    @Test("The closing fence matches the one it closes", arguments: [
        ("1. Run:\n   ```sh\n   ls", "\n   ```"),
        ("1. ```sh\n   ls", "\n   ```"),
        ("1. ```sh\n   ls\n   ```", ""),
        ("````md\n```\nx\n```", "\n````"),
        ("```\nx\n```", ""),
        ("Use ```x``` here", "")
    ])
    func testClosingFence(text: String, closing: String) {
        let export = makeExport((.assistant, text), (.user, "More"))

        #expect(export.markdown.contains(text + closing + "\n\n**You**"))
    }

    @Test("The file name is the title without characters that file systems reserve", arguments: [
        ("Weekend plans", "Weekend plans.md"),
        ("TCP/IP: what is it?", "TCP-IP- what is it.md"),
        ("../../etc", "etc.md"),
        (".hidden", "hidden.md"),
        ("???", "Chat.md"),
        ("日本語 🌈", "日本語 🌈.md")
    ])
    func testFileName(title: String, fileName: String) {
        #expect(makeExport(title: title, (.user, "Hi")).fileName == fileName)
    }
}
