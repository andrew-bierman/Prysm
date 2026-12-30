//
//  CodeSyntaxHighlighterTests.swift
//  PrysmTests
//

import Foundation
import SwiftUI
import Testing
@testable import Prysm

@Suite("Code syntax highlighter")
struct CodeSyntaxHighlighterTests {

    @Test("Resolves common Markdown fence aliases and falls back to plainText")
    nonisolated func testFenceLanguageResolution() {
        #expect(CodeLanguage.resolve(fenceInfo: "swift") == .swift)
        #expect(CodeLanguage.resolve(fenceInfo: "TSX title=\"App.tsx\"") == .typescript)
        #expect(CodeLanguage.resolve(fenceInfo: "py") == .python)
        #expect(CodeLanguage.resolve(fenceInfo: "rs") == .rust)
        #expect(CodeLanguage.resolve(fenceInfo: "c++") == .cpp)
        #expect(CodeLanguage.resolve(fenceInfo: "c#") == .csharp)
        #expect(CodeLanguage.resolve(fenceInfo: "sqlite") == .sql)
        #expect(CodeLanguage.resolve(fenceInfo: "yml") == .yaml)
        #expect(CodeLanguage.resolve(fenceInfo: "svg") == .xml)
        #expect(CodeLanguage.resolve(fenceInfo: "scss") == .css)
        #expect(CodeLanguage.resolve(fenceInfo: "unknown") == .plainText)
        #expect(CodeLanguage.resolve(fenceInfo: nil) == .plainText)
    }

    @Test("Classifies keywords, strings, comments, numbers, and markup tags losslessly")
    nonisolated func testTokenizationAcrossLanguages() {
        let swift = CodeSyntaxHighlighter.tokenize("let count = 42 // answer\nlet s = \"hi\"", language: .swift)
        #expect(swift.contains(CodeToken(kind: .keyword, text: "let")))
        #expect(swift.contains(CodeToken(kind: .number, text: "42")))
        #expect(swift.contains(CodeToken(kind: .comment, text: "// answer")))
        #expect(swift.contains(CodeToken(kind: .string, text: "\"hi\"")))

        let sql = CodeSyntaxHighlighter.tokenize("SELECT * FROM chats -- recent", language: .sql)
        #expect(sql.contains(CodeToken(kind: .keyword, text: "SELECT")))
        #expect(sql.contains(CodeToken(kind: .keyword, text: "FROM")))
        #expect(sql.contains(CodeToken(kind: .comment, text: "-- recent")))

        let html = CodeSyntaxHighlighter.tokenize("<section class=\"hero\"><!-- note --></section>", language: .html)
        #expect(html.contains(CodeToken(kind: .keyword, text: "section")))
        #expect(html.contains(CodeToken(kind: .string, text: "\"hero\"")))
        #expect(html.contains(CodeToken(kind: .comment, text: "<!-- note -->")))

        let sample = "/* c */ <div class=\"a\">let x = 0xFF // end\n</div>"
        for language in CodeLanguage.allCases {
            let tokens = CodeSyntaxHighlighter.tokenize(sample, language: language)
            #expect(tokens.map(\.text).joined() == sample)
        }
    }

    @Test("Produces adaptive AttributedString runs with foreground colors and preserves plainText")
    nonisolated func testHighlightedAttributedString() {
        let code = "let answer = 42 // done"
        let dark = CodeSyntaxHighlighter.highlight(code, fenceInfo: "swift", colorScheme: .dark)
        let light = CodeSyntaxHighlighter.highlight(code, fenceInfo: "swift", colorScheme: .light)

        #expect(String(dark.characters) == code)
        #expect(String(light.characters) == code)
        #expect(dark.runs.contains { $0[AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute.self] != nil })
        #expect(light.runs.contains { $0[AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute.self] != nil })
        #expect(dark != light)

        let plain = CodeSyntaxHighlighter.highlight(code, fenceInfo: nil, colorScheme: .dark)
        #expect(String(plain.characters) == code)
        #expect(plain.runs.allSatisfy { $0[AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute.self] == nil })
    }
}
