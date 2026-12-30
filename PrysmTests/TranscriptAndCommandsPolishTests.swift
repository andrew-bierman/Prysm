//
//  TranscriptAndCommandsPolishTests.swift
//  PrysmTests
//

import Foundation
import FoundationModels
import SwiftUI
import Testing
@testable import Prysm

struct TranscriptAndCommandsPolishTests {
    @Test("TranscriptEntryView pre-extracts prompt and response turns, joins multi-segments, and equates unchanged turns")
    @MainActor
    func transcriptEntryPreExtractionAndEquatable() {
        let promptEntry = Transcript.Entry.prompt(
            Transcript.Prompt(
                id: "p-1",
                segments: [
                    .text(Transcript.TextSegment(content: "Explain")),
                    .text(Transcript.TextSegment(content: "Liquid Glass"))
                ]
            )
        )
        let responseEntry = Transcript.Entry.response(
            Transcript.Response(
                id: "r-1",
                assetIDs: [],
                segments: [.text(Transcript.TextSegment(content: "Liquid Glass adapts to light and motion."))]
            )
        )
        let emptyEntry = Transcript.Entry.prompt(
            Transcript.Prompt(
                id: "p-empty",
                segments: [.text(Transcript.TextSegment(content: ""))]
            )
        )

        let promptTurn = TranscriptEntryView.extractTurn(from: promptEntry)
        #expect(promptTurn == TranscriptEntryView.ExtractedTurn(entryID: "p-1", text: "Explain Liquid Glass", isFromUser: true))

        let responseTurn = TranscriptEntryView.extractTurn(from: responseEntry)
        #expect(
            responseTurn == TranscriptEntryView.ExtractedTurn(
                entryID: "r-1",
                text: "Liquid Glass adapts to light and motion.",
                isFromUser: false
            )
        )

        #expect(TranscriptEntryView.extractTurn(from: emptyEntry) == nil)

        // Equatable diffing skips unchanged historical turns during streaming renders without UUID churn.
        let viewA = TranscriptEntryView(entry: responseEntry)
        let viewB = TranscriptEntryView(entry: responseEntry)
        let viewC = TranscriptEntryView(entry: promptEntry)
        #expect(viewA == viewB)
        #expect(viewA != viewC)
    }

    @Test("ChatCommands.copyableMarkdown formats non-empty saved chats and disables on nil or empty transcripts")
    func chatCommandsCopyableMarkdown() async {
        #expect(ChatCommands.copyableMarkdown(for: nil) == nil)

        let emptyChat = StoredChat(
            id: UUID(),
            created: Date(timeIntervalSince1970: 1_700_000_000),
            messages: []
        )
        #expect(ChatCommands.copyableMarkdown(for: emptyChat) == nil)

        var activeChat = StoredChat(
            id: UUID(),
            created: Date(timeIntervalSince1970: 1_700_000_000),
            messages: [
                StoredMessage(id: "u1", role: .user, text: "Write a Swift snippet"),
                StoredMessage(id: "a1", role: .assistant, text: "```swift\nlet ready = true")
            ]
        )
        activeChat.title = "Swift Snippet"

        let markdown = await Task.detached {
            ChatCommands.copyableMarkdown(for: activeChat)
        }.value

        #expect(markdown?.hasPrefix("# Swift Snippet\n\n") == true)
        #expect(markdown?.contains("```swift\nlet ready = true\n```") == true)
    }

    @Test("LanguageModelInfo pre-computes capabilitiesSummary once upon initialization")
    @MainActor
    func languageModelInfoPrecomputedCapabilities() {
        let info = LanguageModelInfo(
            id: "test-model",
            name: "Test Model",
            description: "Fast local model",
            capabilities: ["On-device", "Zero latency", "Private"],
            icon: "cpu",
            accentColor: .blue
        )
        #expect(info.capabilitiesSummary == "On-device · Zero latency · Private")
        #expect(info.isPro == false)

        let emptyCaps = LanguageModelInfo(
            id: "minimal",
            name: "Minimal",
            description: "Minimal model",
            capabilities: [],
            icon: "sparkles",
            accentColor: .purple,
            isPro: true
        )
        #expect(emptyCaps.capabilitiesSummary.isEmpty)
        #expect(emptyCaps.isPro == true)
    }
}
