//
//  TokenCountingTests.swift
//  PrysmTests
//

import Testing
import Foundation
import FoundationModels
@testable import Prysm

@MainActor
struct TokenCountingTests {

    @Test("estimateTokens returns 0 for empty string")
    func testEstimateTokensEmpty() {
        #expect(estimateTokens("") == 0)
    }

    @Test("estimateTokens returns at least 1 for whitespace and short strings")
    func testEstimateTokensWhitespaceAndShort() {
        #expect(estimateTokens(" ") == 1)
        #expect(estimateTokens("   ") == 1)
        #expect(estimateTokens("hi") == 1)
    }

    @Test("estimateTokens scales with character count")
    func testEstimateTokensScaling() {
        #expect(estimateTokens(String(repeating: "a", count: 9)) == 2)
        #expect(estimateTokens(String(repeating: "a", count: 45)) == 10)
    }

    @Test("estimateTokensForStructured estimates based on JSON representation")
    func testEstimateTokensForStructured() {
        let content = GeneratedContent(properties: ["title": "Prysm", "kind": "test"])
        let expected = estimateTokens(content.jsonString)
        #expect(expected > 0)
        #expect(estimateTokensForStructured(content) == expected)
    }

    @Test("Transcript safeEstimatedTokenCount adds 25% buffer and 100 system overhead")
    func testSafeEstimatedTokenCount() {
        let prompt = Transcript.Prompt(
            id: "p1",
            segments: [.text(Transcript.TextSegment(content: String(repeating: "x", count: 45)))]
        )
        let transcript = Transcript(entries: [.prompt(prompt)])

        let base = transcript.estimatedTokenCount
        #expect(base == 10)
        #expect(transcript.safeEstimatedTokenCount == 10 + 2 + 100)
    }

    @Test("isApproachingLimit detects when safeEstimatedTokenCount exceeds threshold")
    func testIsApproachingLimit() {
        let prompt = Transcript.Prompt(
            id: "p1",
            segments: [.text(Transcript.TextSegment(content: String(repeating: "x", count: 45)))]
        )
        let transcript = Transcript(entries: [.prompt(prompt)])

        // safeEstimatedTokenCount is 112
        #expect(!transcript.isApproachingLimit(threshold: 0.70, maxTokens: 4096))
        #expect(transcript.isApproachingLimit(threshold: 0.70, maxTokens: 100))
    }

    @Test("entriesWithinTokenBudget preserves chronological order without instructions")
    func testEntriesWithinTokenBudgetWithoutInstructions() {
        let p1 = Transcript.Entry.prompt(Transcript.Prompt(id: "p1", segments: [.text(Transcript.TextSegment(content: String(repeating: "a", count: 45)))]))
        let r1 = Transcript.Entry.response(Transcript.Response(id: "r1", assetIDs: [], segments: [.text(Transcript.TextSegment(content: String(repeating: "b", count: 45)))]))
        let p2 = Transcript.Entry.prompt(Transcript.Prompt(id: "p2", segments: [.text(Transcript.TextSegment(content: String(repeating: "c", count: 45)))]))
        let r2 = Transcript.Entry.response(Transcript.Response(id: "r2", assetIDs: [], segments: [.text(Transcript.TextSegment(content: String(repeating: "d", count: 45)))]))

        let transcript = Transcript(entries: [p1, r1, p2, r2])
        // Each entry is 10 tokens; budget 25 fits only the 2 most recent entries [p2, r2]
        let kept = transcript.entriesWithinTokenBudget(25)

        #expect(kept.map(\.id) == ["p2", "r2"])
    }

    @Test("entriesWithinTokenBudget keeps instructions first and remaining entries in chronological order")
    func testEntriesWithinTokenBudgetWithInstructions() {
        let inst = Transcript.Entry.instructions(Transcript.Instructions(id: "inst", segments: [.text(Transcript.TextSegment(content: String(repeating: "i", count: 45)))], toolDefinitions: []))
        let p1 = Transcript.Entry.prompt(Transcript.Prompt(id: "p1", segments: [.text(Transcript.TextSegment(content: String(repeating: "a", count: 45)))]))
        let r1 = Transcript.Entry.response(Transcript.Response(id: "r1", assetIDs: [], segments: [.text(Transcript.TextSegment(content: String(repeating: "b", count: 45)))]))
        let p2 = Transcript.Entry.prompt(Transcript.Prompt(id: "p2", segments: [.text(Transcript.TextSegment(content: String(repeating: "c", count: 45)))]))
        let r2 = Transcript.Entry.response(Transcript.Response(id: "r2", assetIDs: [], segments: [.text(Transcript.TextSegment(content: String(repeating: "d", count: 45)))]))

        let transcript = Transcript(entries: [inst, p1, r1, p2, r2])
        // Each entry is 10 tokens; budget 35 fits inst (10) + p2 (10) + r2 (10) = 30
        let kept = transcript.entriesWithinTokenBudget(35)

        #expect(kept.map(\.id) == ["inst", "p2", "r2"])
    }

    @Test("entriesWithinTokenBudget returns only instructions when budget is exhausted")
    func testEntriesWithinTokenBudgetExhausted() {
        let inst = Transcript.Entry.instructions(Transcript.Instructions(id: "inst", segments: [.text(Transcript.TextSegment(content: String(repeating: "i", count: 45)))], toolDefinitions: []))
        let p1 = Transcript.Entry.prompt(Transcript.Prompt(id: "p1", segments: [.text(Transcript.TextSegment(content: String(repeating: "a", count: 45)))]))

        let transcript = Transcript(entries: [inst, p1])
        let kept = transcript.entriesWithinTokenBudget(10)

        #expect(kept.map(\.id) == ["inst"])
    }

    @Test("entriesWithinTokenBudget scales linearly and preserves order across large transcripts")
    func testEntriesWithinTokenBudgetLargeTranscript() {
        var entries: [Transcript.Entry] = [
            .instructions(Transcript.Instructions(
                id: "inst",
                segments: [.text(Transcript.TextSegment(content: String(repeating: "i", count: 45)))],
                toolDefinitions: []
            ))
        ]
        for idx in 0..<120 {
            let content = String(repeating: "x", count: 45) // 10 tokens each
            if idx.isMultiple(of: 2) {
                entries.append(.prompt(Transcript.Prompt(
                    id: "e-\(idx)",
                    segments: [.text(Transcript.TextSegment(content: content))]
                )))
            } else {
                entries.append(.response(Transcript.Response(
                    id: "e-\(idx)",
                    assetIDs: [],
                    segments: [.text(Transcript.TextSegment(content: content))]
                )))
            }
        }

        let transcript = Transcript(entries: entries)
        // Budget 65 fits inst (10) + last 5 entries (50) = 60 tokens
        let kept = transcript.entriesWithinTokenBudget(65)
        #expect(kept.map(\.id) == ["inst", "e-115", "e-116", "e-117", "e-118", "e-119"])
    }

    @Test("estimateTokens fast ASCII path matches exact grapheme counts for ASCII, CRLF, and Unicode")
    func testEstimateTokensFastPathParity() {
        let samples = [
            "Hello world from Prysm streaming!",
            String(repeating: "abcdefghi", count: 25),
            String(repeating: "\r\n", count: 9), // 9 grapheme clusters -> ceil(9 / 4.5) == 2
            "👨‍👩‍👧‍👦👩‍👩‍👧‍👦 café 日本語テスト",
            "Mixed ASCII and é accent with \r\n newline"
        ]
        for sample in samples {
            let expected = max(1, Int(ceil(Double(sample.count) / 4.5)))
            #expect(estimateTokens(sample) == expected)
        }
    }
}
