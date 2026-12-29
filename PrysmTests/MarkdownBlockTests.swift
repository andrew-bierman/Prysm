//
//  MarkdownBlockTests.swift
//  PrysmTests
//
//  Testing how a message is split into headings, lists, code and text
//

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
}
