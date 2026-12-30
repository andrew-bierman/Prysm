//
//  StoreAndDaySectionPerfTests.swift
//  PrysmTests
//

import Foundation
import FoundationModels
import Testing
@testable import Prysm

@MainActor
struct StoreAndDaySectionPerfTests {

    // MARK: - StoredChat.title(for:) O(80) streaming parity

    @Test("StoredChat.title collapses whitespace and truncates accurately at every 80-character boundary")
    func testStoredChatTitleBoundaries() {
        func title(_ text: String) -> String {
            StoredChat.title(for: [StoredMessage(id: "p1", role: .user, text: text)])
        }

        // Exactly 80 characters stays untouched even with trailing whitespace
        let exact80 = String(repeating: "a", count: 80)
        #expect(title(exact80) == exact80)
        #expect(title("  \(exact80)  \n\t ") == exact80)

        // 79 chars + space + word trims trailing space before ellipsis
        let boundary79 = String(repeating: "a", count: 79) + " next"
        #expect(title(boundary79) == String(repeating: "a", count: 79) + "…")

        // 80 chars + space + word appends ellipsis directly after char 80
        let boundary80 = exact80 + " more"
        #expect(title(boundary80) == exact80 + "…")

        // Very long prompt stops scanning early and matches collapsed prefix
        let longPrompt = "  hello\t\nworld  " + String(repeating: "word ", count: 2_000)
        let result = title(longPrompt)
        #expect(result.hasPrefix("hello world word "))
        #expect(result.hasSuffix("…"))
        #expect(result.count <= 81)
    }

    @Test("StoredMessage single-segment and multi-segment extraction skips empty text segments")
    func testStoredMessageSegmentFastPath() {
        let single = Transcript.Entry.prompt(Transcript.Prompt(
            id: "s1",
            segments: [.text(Transcript.TextSegment(content: "Only one"))]
        ))
        #expect(StoredMessage(entry: single) == StoredMessage(id: "s1", role: .user, text: "Only one"))

        let mixed = Transcript.Entry.response(Transcript.Response(
            id: "r1",
            assetIDs: [],
            segments: [
                .text(Transcript.TextSegment(content: "")),
                .text(Transcript.TextSegment(content: "alpha")),
                .text(Transcript.TextSegment(content: "")),
                .text(Transcript.TextSegment(content: "beta")),
                .text(Transcript.TextSegment(content: "gamma"))
            ]
        ))
        #expect(StoredMessage(entry: mixed) == StoredMessage(id: "r1", role: .assistant, text: "alpha beta gamma"))
    }

    // MARK: - ConversationStore shared decoder & non-JSON filtering

    @Test("ConversationStore ignores non-JSON files and round-trips chats and open chat ID via shared decoder")
    func testConversationStoreSharedDecoderAndNonJSONSkip() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PrysmTests.SharedDecoder.\(UUID().uuidString)", isDirectory: true)
        let store = ConversationStore(directory: dir)
        defer { try? FileManager.default.removeItem(at: dir) }

        let chat = StoredChat(
            id: UUID(),
            created: Date(timeIntervalSince1970: 1_760_000_000),
            messages: [StoredMessage(id: "p1", role: .user, text: "Hello Prysm")]
        )
        #expect(store.save(chat))
        store.saveOpenChatID(chat.id)

        // Drop a non-JSON sibling file using a UUID stem; loadAllChats must ignore it.
        let stray = dir.appendingPathComponent("chats/\(UUID().uuidString).tmp")
        try Data("not json".utf8).write(to: stray)

        #expect(store.loadChat(chat.id) == chat)
        #expect(store.loadOpenChatID() == chat.id)
        #expect(store.loadAllChats() == [chat])
    }

    // MARK: - ChatDaySection cached day-interval bounds

    @Test("ChatDaySection groups multiple same-day chats and DST transition boundaries accurately")
    func testChatDaySectionDayBoundsAndDST() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))

        // 2026-03-08 is US spring-forward DST day (23-hour day in America/Los_Angeles).
        func date(_ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0) throws -> Date {
            try #require(calendar.date(from: DateComponents(
                timeZone: calendar.timeZone,
                year: 2026,
                month: month,
                day: day,
                hour: hour,
                minute: minute
            )))
        }

        let march9Early = StoredChat(id: UUID(), created: try date(3, 9, 0, 5), messages: [])
        let march8Late = StoredChat(id: UUID(), created: try date(3, 8, 23, 50), messages: [])
        let march8Noon = StoredChat(id: UUID(), created: try date(3, 8, 12, 0), messages: [])
        let march8Early = StoredChat(id: UUID(), created: try date(3, 8, 0, 15), messages: [])
        let march7Late = StoredChat(id: UUID(), created: try date(3, 7, 23, 55), messages: [])

        let sections = ChatDaySection.sections(
            for: [march9Early, march8Late, march8Noon, march8Early, march7Late],
            calendar: calendar
        )
        #expect(sections.count == 3)
        #expect(sections[0].chats.map(\.id) == [march9Early.id])
        #expect(sections[1].chats.map(\.id) == [march8Late.id, march8Noon.id, march8Early.id])
        #expect(sections[2].chats.map(\.id) == [march7Late.id])
    }
}
