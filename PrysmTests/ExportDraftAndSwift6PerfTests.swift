//
//  ExportDraftAndSwift6PerfTests.swift
//  PrysmTests
//

import Foundation
import FoundationModels
import Testing
@testable import Prysm

struct ExportDraftAndSwift6PerfTests {
    @Test("ASCII fast-path ConversationExport.fileName matches Unicode reference across punctuation, controls, and 240-byte boundaries")
    func asciiFileNameDifferentialEquivalence() {
        let titles = [
            "",
            "   ",
            "...",
            "---",
            ".hidden-file",
            "Swift 6.2 Concurrency Guide",
            "TCP/IP: what is it?",
            "A/B\\C:D*E?F\"G<H>I|J",
            "Line1\r\nLine2\nLine3\rLine4",
            "\tLeading and trailing tabs\t",
            "Null\u{0000}Bell\u{0007}Del\u{007F}End",
            "../../etc/passwd",
            String(repeating: "a", count: 239),
            String(repeating: "a", count: 240),
            String(repeating: "a", count: 241),
            String(repeating: "a", count: 238) + " - " + String(repeating: "b", count: 30),
            String(repeating: ".", count: 250) + "tail",
            "日本語 🌈 Swift",
            "Café \u{00E9} notes",
            "Family 👩‍👩‍👧‍👦 chat"
        ]

        let created = Date(timeIntervalSince1970: 1_700_000_000)
        for title in titles {
            var chat = StoredChat(id: UUID(), created: created, messages: [
                StoredMessage(id: "1", role: .user, text: "Hello")
            ])
            chat.title = title
            let export = ConversationExport(chat: chat)
            let expected = ConversationExport.unicodeSanitizedFileName(title)
            #expect(export.fileName == expected, "Mismatch for title: \(title.debugDescription)")
        }
    }

    @Test("UTF-8 slice-based closingCodeFence handles inline backticks, CRLF, list-indented fences, and Sendable off-main-actor export")
    func utf8ClosingCodeFenceAndDetachedExport() async {
        let created = Date(timeIntervalSince1970: 1_700_000_000)
        var chat = StoredChat(
            id: UUID(),
            created: created,
            messages: [
                StoredMessage(id: "1", role: .user, text: "Show `inline` and fenced code"),
                StoredMessage(
                    id: "2",
                    role: .assistant,
                    text: "1. ```swift\r\n   let label = `backtick` // inline tick inside open fence\r\n   let count = 42"
                ),
                StoredMessage(id: "3", role: .user, text: "Next message")
            ]
        )
        chat.title = "Detached Export: Swift 6?"
        let export = ConversationExport(chat: chat)

        let result = await Task.detached {
            (export.fileName, export.markdown, export == ConversationExport(chat: chat))
        }.value

        #expect(result.0 == "Detached Export- Swift 6.md")
        #expect(result.1.contains("   let count = 42\n   ```\n\n**You**\n\nNext message"))
        #expect(result.2 == true)
    }

    @Test("nonisolated InstructionsDraft.budgetMetrics matches individual queries and runs off the main actor")
    func instructionsDraftBudgetMetricsOffMainActor() async {
        let preset = instructionTemplates[0]
        let draft = InstructionsDraft(
            useCustomInstructions: true,
            instructions: "  \(preset.instructions)\r\n"
        )

        let detachedMetrics = await Task.detached {
            (
                draft.budgetMetrics(in: 4096),
                draft.matchingTemplate,
                ModelUnavailabilityReason.from(.modelNotReady)?.showsRetryCheck
            )
        }.value

        let metrics = detachedMetrics.0
        #expect(metrics.characterCount == fastCharacterCount(draft.instructions))
        #expect(metrics.estimatedTokens == draft.estimatedTokens)
        #expect(metrics.isTrimmedEmpty == false)
        #expect(metrics.contextShare == draft.contextShare(in: 4096))
        #expect(metrics.fillFraction == draft.budgetFillFraction(in: 4096))
        #expect(metrics.exceedsRecommendedBudget == draft.exceedsRecommendedBudget(in: 4096))
        #expect(detachedMetrics.1 == preset)
        #expect(detachedMetrics.2 == true)

        // Already-trimmed ASCII fast path preserves exact string equality.
        let cleanDraft = InstructionsDraft(useCustomInstructions: false, instructions: preset.instructions)
        #expect(cleanDraft.trimmedInstructions == preset.instructions)

        let emptyMetrics = InstructionsDraft(useCustomInstructions: true, instructions: " \t\n ").budgetMetrics(in: 4096)
        #expect(emptyMetrics.isTrimmedEmpty == true)
        #expect(emptyMetrics.estimatedTokens == 0)
        #expect(emptyMetrics.fillFraction == 0)
        #expect(emptyMetrics.exceedsRecommendedBudget == false)
    }

    @Test("ConversationSummary supports Equatable comparison and structured highlight detection")
    @MainActor
    func conversationSummaryEquatable() {
        let first = ConversationSummary(
            summary: "Discussed Swift 6 actor isolation.",
            keyTopics: ["Swift 6", "Sendable"],
            userPreferences: ["Concise code"]
        )
        let identical = ConversationSummary(
            summary: "Discussed Swift 6 actor isolation.",
            keyTopics: ["Swift 6", "Sendable"],
            userPreferences: ["Concise code"]
        )
        let emptyHighlights = ConversationSummary(
            summary: "Short chat.",
            keyTopics: [],
            userPreferences: []
        )

        #expect(first == identical)
        #expect(first != emptyHighlights)
        #expect(first.hasStructuredHighlights == true)
        #expect(emptyHighlights.hasStructuredHighlights == false)
    }
}
