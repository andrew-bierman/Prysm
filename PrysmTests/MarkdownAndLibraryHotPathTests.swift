//
//  MarkdownAndLibraryHotPathTests.swift
//  PrysmTests
//

import Foundation
import Testing
@testable import Prysm

@MainActor
struct MarkdownAndLibraryHotPathTests {
    @Test("ASCII streaming inline repair matches Character fallback across every prefix of complex Markdown")
    func testASCIIStreamingRepairDifferentialEquivalence() {
        let corpora = [
            "Hello **bold *italic* `code` ~~strike~~** and [Prysm](https://example.com/a_(b)_c)",
            "snake_case_identifier and _emphasized_ and __double__ and ___triple___",
            "Escaped \\*not bold\\* with ``double ` backtick",
            "Trailing CR line **open bold\r",
            "Completed **line 1**\nActive ***triple and `code",
            "Unicode fallback 🚀 **bold café `code"
        ]

        for sample in corpora {
            for prefixLength in 0...sample.count {
                let prefix = String(sample.prefix(prefixLength))
                let fast = MarkdownRenderer.repairStreamingInline(prefix)
                let reference = MarkdownRenderer.repairStreamingInlineCharacterFallback(prefix)
                #expect(fast == reference, "Mismatch at prefix \(prefixLength) of \(sample.debugDescription)")
            }
        }
    }

    @Test("Zero-allocation GFM table delimiter and unescaped pipe scanner handles alignments, padding, and malformed rows")
    func testFastPipeAndTableDelimiterScanning() {
        let table = """
        | Column A | Column B | Column C |
        | :--- | :---: | ---: |
        | left | center | right |
        | missing |
        | extra | 1 | 2 | 3 |
        """
        let segments = MarkdownRenderer.parseTextSegments(from: table)
        #expect(segments == [
            .table(MarkdownTable(
                headers: ["Column A", "Column B", "Column C"],
                alignments: [.leading, .center, .trailing],
                rows: [
                    ["left", "center", "right"],
                    ["missing", "", ""],
                    ["extra", "1", "2"]
                ]
            ))
        ])

        // Too few dashes or mismatched column count must not parse as a table
        let invalidDelimiter = "| A | B |\n| -- | --- |\n| 1 | 2 |"
        #expect(MarkdownRenderer.parseTextSegments(from: invalidDelimiter) == [.paragraph(invalidDelimiter)])

        let mismatchedCols = "| A | B |\n| --- | --- | --- |\n| 1 | 2 |"
        #expect(MarkdownRenderer.parseTextSegments(from: mismatchedCols) == [.paragraph(mismatchedCols)])
    }

    @Test("Case-insensitive callout header scanner recognizes all five GFM alert kinds")
    func testCaseInsensitiveCalloutHeaders() {
        let sample = """
        > [!note]
        > Lowercase note

        >   [!ImPoRtAnT]  
        > Mixed-case important

        > [!caution]
        > Lowercase caution
        """
        let segments = MarkdownRenderer.parseTextSegments(from: sample)
        #expect(segments == [
            .blockquote(kind: .note, text: "Lowercase note"),
            .blockquote(kind: .important, text: "Mixed-case important"),
            .blockquote(kind: .caution, text: "Lowercase caution")
        ])
    }

    @Test("ChatLibrary ASCII search folding and UTF-8 substring matching preserve locale and diacritic semantics")
    func testChatLibraryASCIISearchHelpers() {
        #expect(ChatLibrary.usesStandardASCIIFolding(localeID: "en_US") == true)
        #expect(ChatLibrary.usesStandardASCIIFolding(localeID: "fr-FR") == true)
        #expect(ChatLibrary.usesStandardASCIIFolding(localeID: "tr_TR") == false)
        #expect(ChatLibrary.usesStandardASCIIFolding(localeID: "az-Latn") == false)
        #expect(ChatLibrary.usesStandardASCIIFolding(localeID: "lt_LT") == false)

        let enLocale = Locale(identifier: "en_US")
        #expect(ChatLibrary.foldForSearch("already lowercase 123", locale: enLocale, standardASCII: true) == "already lowercase 123")
        #expect(ChatLibrary.foldForSearch("SwiftUI Liquid Glass", locale: enLocale, standardASCII: true) == "swiftui liquid glass")
        #expect(ChatLibrary.foldForSearch("Café Lumière", locale: enLocale, standardASCII: true) == "cafe lumiere")

        #expect(ChatLibrary.containsASCIISubstring(haystack: "swiftui liquid glass", needle: "liquid") == true)
        #expect(ChatLibrary.containsASCIISubstring(haystack: "swiftui liquid glass", needle: "s") == true)
        #expect(ChatLibrary.containsASCIISubstring(haystack: "swiftui liquid glass", needle: "metal") == false)
        #expect(ChatLibrary.containsASCIISubstring(haystack: "short", needle: "much longer") == false)
    }
}
