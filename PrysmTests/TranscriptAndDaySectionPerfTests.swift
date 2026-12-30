//
//  TranscriptAndDaySectionPerfTests.swift
//  PrysmTests
//

import Foundation
import SwiftUI
import Testing
@testable import Prysm

@MainActor
struct TranscriptAndDaySectionPerfTests {
    @Test("MarkdownRenderer inline prefilter skips plain prose and detects syntax triggers")
    func testInlineMarkdownPrefilter() {
        #expect(!MarkdownRenderer.mayContainInlineMarkdown("Plain streaming answer with numbers 123 and punctuation!"))
        #expect(!MarkdownRenderer.mayContainInlineMarkdown("Line one\nLine two with emoji 🚀"))
        #expect(MarkdownRenderer.mayContainInlineMarkdown("Has **bold** text"))
        #expect(MarkdownRenderer.mayContainInlineMarkdown("Has `code` span"))
        #expect(MarkdownRenderer.mayContainInlineMarkdown("Visit https://example.com"))
        #expect(MarkdownRenderer.mayContainInlineMarkdown("Visit www.example.com"))
        #expect(MarkdownRenderer.mayContainInlineMarkdown("Email user@example.com"))
        #expect(MarkdownRenderer.mayContainInlineMarkdown("Entity &amp; test"))
        #expect(MarkdownRenderer.mayContainInlineMarkdown("CRLF\r\nline"))

        let plain = "Just a normal sentence with quotes \"hello\" and dashes -- fine."
        let parsed = MarkdownRenderer.parseInlineAttributedString(plain, repairStreaming: true)
        #expect(String(parsed.characters) == plain)
        #expect(parsed.runs.allSatisfy { $0.link == nil && $0.swiftUI.underlineStyle == nil })

        let linked = MarkdownRenderer.parseInlineAttributedString("Read [docs](https://apple.com) now")
        let underlined = linked.runs
            .filter { $0.swiftUI.underlineStyle != nil }
            .map { String(linked[$0.range].characters) }
        #expect(underlined == ["docs"])
    }

    @Test("ChatDaySection handles monotonic descending, ascending, and interleaved day sequences identically")
    func testChatDaySectionMonotonicAndOutOfOrder() throws {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = try #require(TimeZone(secondsFromGMT: 0))

        func dayDate(_ day: Int, hour: Int) throws -> Date {
            try #require(utc.date(from: DateComponents(timeZone: utc.timeZone, year: 2026, month: 6, day: day, hour: hour)))
        }

        let d1 = StoredChat(id: UUID(), created: try dayDate(1, hour: 10), messages: [])
        let d2a = StoredChat(id: UUID(), created: try dayDate(2, hour: 9), messages: [])
        let d2b = StoredChat(id: UUID(), created: try dayDate(2, hour: 18), messages: [])
        let d3 = StoredChat(id: UUID(), created: try dayDate(3, hour: 12), messages: [])

        // Monotonic descending (fast path, zero dictionary allocation)
        let descending = ChatDaySection.sections(for: [d3, d2b, d2a, d1], calendar: utc)
        #expect(descending.count == 3)
        #expect(descending[0].chats.map(\.id) == [d3.id])
        #expect(descending[1].chats.map(\.id) == [d2b.id, d2a.id])
        #expect(descending[2].chats.map(\.id) == [d1.id])

        // Ascending then revisited day (fallback index path)
        let interleaved = ChatDaySection.sections(for: [d2b, d3, d1, d2a], calendar: utc)
        #expect(interleaved.count == 3)
        #expect(interleaved[0].chats.map(\.id) == [d2b.id, d2a.id])
        #expect(interleaved[1].chats.map(\.id) == [d3.id])
        #expect(interleaved[2].chats.map(\.id) == [d1.id])
    }
}
