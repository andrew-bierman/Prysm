//
//  TokenCountingAndModelServicePerfTests.swift
//  PrysmTests
//

import Foundation
import FoundationModels
import Testing
@testable import Prysm

@MainActor
struct TokenCountingAndModelServicePerfTests {
    @Test("fastCharacterCount and estimateTokens handle CRLF, standalone CR, LF, and mixed Unicode identically to String.count")
    func testFastCharacterCountCRLFAndUnicodeParity() {
        let samples = [
            "",
            "\r",
            "\n",
            "\r\n",
            "\r\r\n",
            "\r\n\r\n\r",
            "Line 1\r\nLine 2\r\nLine 3\r\n",
            String(repeating: "abc\r\n", count: 40),
            "Emoji 🚀👨‍👩‍👧‍👦 and café\r\nwith CRLF"
        ]

        for sample in samples {
            #expect(fastCharacterCount(sample) == sample.count)
            let expectedTokens = sample.isEmpty ? 0 : max(1, Int(ceil(Double(sample.count) / 4.5)))
            #expect(estimateTokens(sample) == expectedTokens)
        }
    }

    @Test("Token counting and LiveModelService.normalizedInstructions run off the main actor under Swift 6 concurrency")
    func testNonisolatedTokenCountingAndInstructionNormalization() async {
        let detachedCheck = await Task.detached { () -> Bool in
            let inst = Transcript.Entry.instructions(Transcript.Instructions(
                id: "inst",
                segments: [.text(Transcript.TextSegment(content: String(repeating: "i", count: 45)))],
                toolDefinitions: []
            ))
            let prompt = Transcript.Entry.prompt(Transcript.Prompt(
                id: "p1",
                segments: [.text(Transcript.TextSegment(content: String(repeating: "p", count: 45)))]
            ))
            let response = Transcript.Entry.response(Transcript.Response(
                id: "r1",
                assetIDs: [],
                segments: [.text(Transcript.TextSegment(content: String(repeating: "r", count: 45)))]
            ))
            let transcript = Transcript(entries: [inst, prompt, response])

            let countOK = transcript.estimatedTokenCount == 30
            let safeOK = transcript.safeEstimatedTokenCount == 30 + 7 + 100
            let sliceOK = transcript.entriesWithinTokenBudget(25).map(\.id) == ["inst", "r1"]

            let normNilEmpty = LiveModelService.normalizedInstructions(nil) == nil
                && LiveModelService.normalizedInstructions("") == nil
                && LiveModelService.normalizedInstructions("   \t\r\n  ") == nil
                && LiveModelService.normalizedInstructions("\u{00A0}\u{3000}") == nil
            let normKeep = LiveModelService.normalizedInstructions("  Be concise. ") == "  Be concise. "
                && LiveModelService.normalizedInstructions("\u{00A0}日本語") == "\u{00A0}日本語"

            let announcement = ChatAnnouncement.finished
            return countOK && safeOK && sliceOK && normNilEmpty && normKeep && announcement.rawValue == "Answer finished"
        }.value

        #expect(detachedCheck)
    }
}
