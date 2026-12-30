//
//  MarkdownBlockTests.swift
//  PrysmTests
//
//  Testing how a message is split into headings, lists, code and text
//

import Foundation
import Testing
@testable import Prysm

@MainActor
struct MarkdownBlockTests {

    private func parse(_ content: String) -> [MarkdownBlock] {
        MarkdownRenderer.parseBlocks(from: content)
    }

    @Test("Headings keep their level and text")
    func testHeadings() {
        #expect(parse("# One\nText\n\n### Three **bold**\n") == [
            .heading(level: 1, text: "One"),
            .text("Text"),
            .heading(level: 3, text: "Three **bold**")
        ])
        for text in ["#hashtag", "#", "####### seven", "C# is a language"] {
            #expect(parse(text) == [.text(text)], "Not a heading")
        }
    }

    @Test("Lists keep their markers and nesting, however deep the indentation")
    func testLists() {
        #expect(parse("Buy:\n- Fruit\n  - Apples\n    * Red\n  - Pears\n- Milk") == [
            .text("Buy:"),
            .listItem(level: 0, marker: "•", text: "Fruit"),
            .listItem(level: 1, marker: "•", text: "Apples"),
            .listItem(level: 2, marker: "•", text: "Red"),
            .listItem(level: 1, marker: "•", text: "Pears"),
            .listItem(level: 0, marker: "•", text: "Milk")
        ])
        #expect(parse("1. First\n\n   More on it\n2) Second\n\t+ Inner") == [
            .listItem(level: 0, marker: "1.", text: "First"),
            .text("   More on it"),
            .listItem(level: 0, marker: "2)", text: "Second"),
            .listItem(level: 1, marker: "•", text: "Inner")
        ])
        #expect(parse("- First\n  goes on\nAfter") == [
            .listItem(level: 0, marker: "•", text: "First\ngoes on"),
            .text("After")
        ])
    }

    @Test("Text that only resembles a list stays as typed")
    func testNotLists() {
        for text in ["-5 degrees", "2025 was good", "3.14 is pi", "*emphasis*", "**bold** start", "- - -", "---", "-"] {
            #expect(parse(text) == [.text(text)])
        }
    }

    @Test("Code keeps its indentation and is never read as headings or lists")
    func testCode() {
        #expect(parse("- Run:\n```sh\n# comment\n  - x\n\n```\nDone") == [
            .listItem(level: 0, marker: "•", text: "Run:"),
            .codeBlock(language: "sh", code: "# comment\n  - x\n"),
            .text("Done")
        ])
        #expect(parse("```\n# still open") == [.codeBlock(language: nil, code: "# still open")])
        #expect(parse("```") == [.codeBlock(language: nil, code: "")])
    }

    @Test("A code block can show other code blocks")
    func testNestedFences() {
        #expect(parse("````md\n```swift\nlet x\n```\n````\nDone") == [
            .codeBlock(language: "md", code: "```swift\nlet x\n```"),
            .text("Done")
        ])
        #expect(parse("```\n```swift\nlet x\n```") == [.codeBlock(language: nil, code: "```swift\nlet x")])
        #expect(parse("```x``` is code") == [.text("```x``` is code")])
    }

    @Test("Code in a list item loses only the indentation of its fence")
    func testIndentedCode() {
        #expect(parse("1. Run:\n   ```python\n   if x:\n       y()\n\n z\n   ```") == [
            .listItem(level: 0, marker: "1.", text: "Run:"),
            .codeBlock(language: "python", code: "if x:\n    y()\n\nz")
        ])
        #expect(parse("1. ```sh\n   ls\n   ```\n2. Done") == [
            .listItem(level: 0, marker: "1.", text: ""),
            .codeBlock(language: "sh", code: "ls"),
            .listItem(level: 0, marker: "2.", text: "Done")
        ])
    }

    @Test("Tables stay as typed")
    func testTables() {
        let table = "| Name | Size |\n| --- | ---: |\n| **A** | 1 |"
        #expect(parse(table) == [.text(table)])
    }

    /// Every way an answer can be cut off while it arrives.
    @Test("No visible character is lost at any point of an arriving answer")
    func testNothingIsLost() {
        let answer = """
        # Title 🌈
        Intro with *emphasis* and `code`

        1. One
           - Nested مرحبا
             continued
        2. Two
        | a | b |
        |---|---|
        ## End
        - - -
        ```swift
        let x = [1, 2] // - not a list
        """
        // Heading and list markers are drawn in another form, and fences are not drawn
        func visible(_ text: String) -> [Character] {
            text.filter { !$0.isWhitespace && !"#-*+•`".contains($0) }.sorted()
        }
        for length in 0...answer.count {
            let part = String(answer.prefix(length))
            let shown = parse(part).map { block in
                switch block {
                case .text(let text), .heading(_, let text): text
                case .listItem(_, let marker, let text): marker + text
                case .codeBlock(let language, let code): (language ?? "") + code
                }
            }.joined()
            #expect(visible(shown) == visible(part), "After \(length) characters")
        }
    }

    @Test("MarkdownRenderCache caches normal blocks/inline spans and skips oversized inputs")
    func testMarkdownRenderCache() {
        let sample = "# Cached Heading\n\nBody with **bold** and [link](https://example.com)"
        let first = parse(sample)
        #expect(MarkdownRenderCache.blocks(for: sample) == first)
        #expect(parse(sample) == first)

        let inline = "Hello **world**"
        let parsedInline = MarkdownRenderer.parseInlineAttributedString(inline)
        #expect(MarkdownRenderCache.inline(for: inline) == parsedInline)

        let oversized = String(repeating: "a", count: 70_000)
        MarkdownRenderCache.storeBlocks([.text(oversized)], for: oversized)
        #expect(MarkdownRenderCache.blocks(for: oversized) == nil)
    }

    @Test("parseTextSegments extracts GFM pipe tables with column alignments and escaped pipes")
    func testTextSegmentTables() {
        let content = """
        Summary before table:

        | Feature | Status | Score |
        | :--- | :---: | ---: |
        | **Streaming** | `Ready` | 100 |
        | A \\| B | Done | 99 |

        Summary after table.
        """
        let segments = MarkdownRenderer.parseTextSegments(from: content)
        #expect(segments == [
            .paragraph("Summary before table:"),
            .table(MarkdownTable(
                headers: ["Feature", "Status", "Score"],
                alignments: [.leading, .center, .trailing],
                rows: [
                    ["**Streaming**", "`Ready`", "100"],
                    ["A | B", "Done", "99"]
                ]
            )),
            .paragraph("Summary after table.")
        ])

        let nonTable = "Run `a | b` in your shell"
        #expect(MarkdownRenderer.parseTextSegments(from: nonTable) == [.paragraph(nonTable)])
    }

    @Test("parseTextSegments extracts plain blockquotes and GitHub-style callout alerts")
    func testTextSegmentBlockquotesAndCallouts() {
        let content = """
        > Plain quoted note
        > across two lines

        Between quotes

        > [!WARNING]
        > All chats stay strictly on-device.
        """
        let segments = MarkdownRenderer.parseTextSegments(from: content)
        #expect(segments == [
            .blockquote(kind: nil, text: "Plain quoted note\nacross two lines"),
            .paragraph("Between quotes"),
            .blockquote(kind: .warning, text: "All chats stay strictly on-device.")
        ])
    }

    @Test("repairStreamingInline closes active trailing emphasis, code, and links idempotently")
    func testStreamingInlineRepair() {
        #expect(MarkdownRenderer.repairStreamingInline("Hello **world") == "Hello **world**")
        #expect(MarkdownRenderer.repairStreamingInline("Hello *world") == "Hello *world*")
        #expect(MarkdownRenderer.repairStreamingInline("Hello ***world") == "Hello ***world***")
        #expect(MarkdownRenderer.repairStreamingInline("Hello ~~world") == "Hello ~~world~~")
        #expect(MarkdownRenderer.repairStreamingInline("Run `swift test") == "Run `swift test`")
        #expect(MarkdownRenderer.repairStreamingInline("See [Prysm](https://example.com/a_(b") == "See [Prysm](https://example.com/a_(b))")

        #expect(MarkdownRenderer.repairStreamingInline("Hello **") == "Hello **")
        #expect(MarkdownRenderer.repairStreamingInline("keep_snake_case_name") == "keep_snake_case_name")

        let streamingAttr = MarkdownRenderer.parseInlineAttributedString("Streaming **bold", repairStreaming: true)
        #expect(String(streamingAttr.characters) == "Streaming bold")

        let completedAttr = MarkdownRenderer.parseInlineAttributedString("Streaming **bold", repairStreaming: false)
        #expect(String(completedAttr.characters) == "Streaming **bold")

        let sample = "Line one **done**\nStreaming **bold with `code` and [docs](https://example.com/path_(1))"
        for prefixLen in 0...sample.count {
            let prefix = String(sample.prefix(prefixLen))
            let once = MarkdownRenderer.repairStreamingInline(prefix)
            let twice = MarkdownRenderer.repairStreamingInline(once)
            #expect(once == twice, "Repair must be idempotent at prefix length \(prefixLen)")
        }
    }

    @Test("MarkdownRenderer caches remain thread-safe across concurrent background tasks")
    func testConcurrentMarkdownParsing() async {
        let sample = """
        # Concurrent Heading
        - First item
          - Nested item

        | Key | Value |
        | --- | ---: |
        | Latency | 1ms |

        ```swift
        let answer = 42
        ```
        """
        let expectedBlocks = MarkdownRenderer.parseBlocks(from: sample)
        await withTaskGroup(of: Bool.self) { group in
            for _ in 0..<16 {
                group.addTask {
                    let blocksMatch = MarkdownRenderer.parseBlocks(from: sample) == expectedBlocks
                    let segments = MarkdownRenderer.parseTextSegments(from: "| A | B |\n| --- | --- |\n| 1 | 2 |")
                    let attr = MarkdownRenderer.parseInlineAttributedString("Hello **Prysm", repairStreaming: true)
                    return blocksMatch && segments.count == 1 && String(attr.characters) == "Hello Prysm"
                }
            }
            for await ok in group {
                #expect(ok)
            }
        }
    }

    @Test("repairStreamingInline plain-text fast path leaves delimiter-free lines unchanged")
    func testStreamingInlinePlainFastPath() {
        let samples = [
            "Plain prose streaming token by token",
            "Completed **bold** line\nPlain trailing line without delimiters",
            "Trailing CRLF plain text\r",
            "Unicode café 🚀 日本語 streaming text",
            "Standalone ) ] \\ characters without openers"
        ]
        for sample in samples {
            #expect(MarkdownRenderer.repairStreamingInline(sample) == sample)
        }
    }

    @Test("parseBlocks preserves CRLF, indented code fences, dividers, and single-line prose")
    func testZeroCopyParseBlocksParity() {
        #expect(MarkdownRenderer.parseBlocks(from: "Just a single line of prose") == [.text("Just a single line of prose")])
        #expect(MarkdownRenderer.parseBlocks(from: "   \n\t\n  ") == [])
        #expect(MarkdownRenderer.parseBlocks(from: "- - -") == [.text("- - -")])

        let crlfDoc = "# Title\r\n\r\n1. ```swift\r\n   let x = 1\r\n   ```\r\n\r\nDone"
        let blocks = MarkdownRenderer.parseBlocks(from: crlfDoc)
        #expect(blocks == [
            .heading(level: 1, text: "Title"),
            .listItem(level: 0, marker: "1.", text: ""),
            .codeBlock(language: "swift", code: "let x = 1"),
            .text("Done")
        ])
    }
}
