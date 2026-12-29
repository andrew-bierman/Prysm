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

    @Test("CRLF line endings track open and closed code fences accurately", arguments: [
        ("```swift\r\nlet x = 1", "\n```"),
        ("```swift\r\nlet x = 1\r\n```", ""),
        ("```swift\r\nlet x = 1\r\n```\r\n", ""),
        ("\r\n```swift\r\nlet x = 1", "\n```"),
        ("```swift\r\nlet x = 1\r\n", "\n```"),
        ("1. Run:\r\n   ```sh\r\n   ls", "\n   ```"),
        ("~~~py\r\nprint(1)", "\n~~~"),
        ("~~~py\r\nprint(1)\r\n~~~\r\n", ""),
        ("```swift\r\nlet x = 1\r\n```\r\n\r\n~~~sh\r\necho hi", "\n~~~")
    ])
    func testCRLFCodeFences(text: String, closing: String) {
        let export = makeExport((.assistant, text), (.user, "More"))

        #expect(export.markdown.contains("**Prysm**\n\n\(text)\(closing)\n\n**You**\n\nMore"))
        #expect(export.plainText.contains("Prysm:\n\(text)\n\nYou:\nMore"))
    }

    @Test("Nested and mismatched code fences only close on a matching outer fence", arguments: [
        ("````md\n```swift\nlet x = 1\n```\nstill inside", "\n````"),
        ("````md\n```swift\nlet x = 1\n```\n````", ""),
        ("````md\n```swift\nlet x = 1\n```\n`````", ""),
        ("```md\n```swift\nlet x = 1", "\n```"),
        ("````md\r\n```swift\r\nlet x = 1\r\n```\r\nstill inside", "\n````"),
        ("~~~~md\n```swift\nlet x = 1\n```\n~~~", "\n~~~~"),
        ("~~~~md\n```swift\nlet x = 1\n```\n~~~~", ""),
        ("```md\n~~~\nlet x = 1", "\n```"),
        ("~~~md\n```\nlet x = 1", "\n~~~")
    ])
    func testNestedCodeFences(text: String, closing: String) {
        let export = makeExport((.assistant, text), (.user, "More"))

        #expect(export.markdown.contains("**Prysm**\n\n\(text)\(closing)\n\n**You**\n\nMore"))
    }

    @Test("Tilde fences preserve indentation, length, and closing rules", arguments: [
        ("~~~swift\nlet x = 1", "\n~~~"),
        ("~~~swift\nlet x = 1\n~~~", ""),
        ("~~~swift\nlet x = 1\n   ~~~   ", ""),
        ("~~~swift\nlet x = 1\n~~~~", ""),
        ("  ~~~py\n  print(1)", "\n  ~~~"),
        ("- ~~~sh\n  ls", "\n  ~~~"),
        ("1. ~~~sh\n   ls", "\n   ~~~"),
        ("1. ~~~sh\n   ls\n   ~~~", ""),
        ("~~not a fence~~", "")
    ])
    func testTildeCodeFences(text: String, closing: String) {
        let export = makeExport((.assistant, text), (.user, "More"))

        #expect(export.markdown.contains("**Prysm**\n\n\(text)\(closing)\n\n**You**\n\nMore"))
    }

    @Test("Exporting a long transcript closes only an unclosed block")
    func testLongTranscriptCodeFenceScanning() {
        let prose = String(repeating: "This is a plain prose line without any code fences.\r\n", count: 200)
        let closedBlock = "```swift\r\n" + String(repeating: "let value = 42\r\n", count: 100) + "```\r\nDone"
        let unclosedBlock = "~~~~python\r\n" + String(repeating: "print('hi')\r\n", count: 100) + "print('cut off')"
        let export = makeExport(
            title: "Long Transcript",
            (.user, prose),
            (.assistant, closedBlock),
            (.assistant, unclosedBlock),
            (.user, "Follow up")
        )

        #expect(
            export.markdown.contains(
                "**You**\n\n\(prose)\n\n**Prysm**\n\n\(closedBlock)\n\n**Prysm**\n\n\(unclosedBlock)\n~~~~\n\n**You**\n\nFollow up"
            )
        )
        #expect(export.plainText.contains("Prysm:\n\(unclosedBlock)\n\nYou:\nFollow up"))
    }

    @Test("Reserved filesystem, control, and newline characters are sanitized in file names", arguments: [
        ("A/B\\C:D*E?F\"G<H>I|J", "A-B-C-D-E-F-G-H-I-J.md"),
        ("First\nSecond", "First-Second.md"),
        ("First\rSecond", "First-Second.md"),
        ("Alert\u{0007}Bell", "Alert-Bell.md"),
        ("Null\u{0000}Byte", "Null-Byte.md"),
        ("\tTabbed Title\t", "Tabbed Title.md"),
        ("  ..--Trimmed--..  ", "Trimmed.md"),
        ("/\\:*?\"<>|\u{0007}\n\r", "Chat.md"),
        ("---...   ...---", "Chat.md"),
        ("", "Chat.md")
    ])
    func testReservedFileNameCharacters(title: String, fileName: String) {
        #expect(makeExport(title: title, (.user, "Hi")).fileName == fileName)
    }

    @Test("Long titles truncate within APFS's 255-byte decomposed filename limit")
    func testFileNameAPFSDecomposedByteLimit() {
        let asciiName = makeExport(title: String(repeating: "a", count: 300), (.user, "Hi")).fileName
        #expect(asciiName == String(repeating: "a", count: 240) + ".md")
        #expect(asciiName.decomposedStringWithCanonicalMapping.utf8.count == 243)

        // Each precomposed é (U+00E9) is 2 UTF-8 bytes in NFC (200 total),
        // but expands to 3 UTF-8 bytes in NFD (300 total > 255 APFS limit).
        let accentedName = makeExport(title: String(repeating: "\u{00E9}", count: 100), (.user, "Hi")).fileName
        #expect(accentedName == String(repeating: "\u{00E9}", count: 80) + ".md")
        #expect(accentedName.decomposedStringWithCanonicalMapping.utf8.count == 243)

        // Each Hangul syllable 한 (U+D55C) is 3 UTF-8 bytes in NFC (120 total),
        // but decomposes to 3 Jamo (9 UTF-8 bytes) in NFD (360 total > 255).
        let hangulName = makeExport(title: String(repeating: "\u{D55C}", count: 40), (.user, "Hi")).fileName
        #expect(hangulName == String(repeating: "\u{D55C}", count: 26) + ".md")
        #expect(hangulName.decomposedStringWithCanonicalMapping.utf8.count == 237)

        // Multi-scalar ZWJ emoji clusters (25 UTF-8 bytes each) are never split mid-grapheme.
        let family = "👩‍👩‍👧‍👦"
        let emojiName = makeExport(title: String(repeating: family, count: 15), (.user, "Hi")).fileName
        #expect(emojiName == String(repeating: family, count: 9) + ".md")
        #expect(emojiName.decomposedStringWithCanonicalMapping.utf8.count == 228)

        // Trailing separators exposed by byte-budget truncation are trimmed before ".md".
        let trimmedAtCut = makeExport(
            title: String(repeating: "a", count: 238) + " - " + String(repeating: "b", count: 20),
            (.user, "Hi")
        ).fileName
        #expect(trimmedAtCut == String(repeating: "a", count: 238) + ".md")

        // A single grapheme cluster exceeding the byte budget falls back to Chat.md.
        let oversizedCluster = "a" + String(repeating: "\u{0301}", count: 130)
        #expect(makeExport(title: oversizedCluster, (.user, "Hi")).fileName == "Chat.md")
    }
}
