//
//  ConversationDisplayTests.swift
//  PrysmTests
//

import Testing
import Foundation
import FoundationModels
@testable import Prysm

@MainActor
struct ConversationDisplayTests {

    private func prompt(_ id: String, _ text: String = "hello") -> Transcript.Entry {
        .prompt(Transcript.Prompt(
            id: id,
            segments: [.text(Transcript.TextSegment(content: text))]
        ))
    }

    private func response(_ id: String, _ text: String = "world") -> Transcript.Entry {
        .response(Transcript.Response(
            id: id,
            assetIDs: [],
            segments: [.text(Transcript.TextSegment(content: text))]
        ))
    }

    private func instructions(_ id: String, _ text: String = "be helpful") -> Transcript.Entry {
        .instructions(Transcript.Instructions(
            id: id,
            segments: [.text(Transcript.TextSegment(content: text))],
            toolDefinitions: []
        ))
    }

    @Test("Archived conversation entries stay visible after the session is replaced")
    func testArchivedEntriesStayVisibleAfterReplacement() {
        var display = ConversationDisplay()
        let oldPrompt = prompt("p1", "First question")
        let oldResponse = response("r1", "First answer")
        display.archive(from: [instructions("inst1"), oldPrompt, oldResponse])

        // New session starts with only its instructions entry
        let displayed = display.displayedEntries(with: [instructions("inst2")])

        #expect(displayed.map(\.id) == ["p1", "r1"])
        #expect(display.archivedEntries.map(\.id) == ["p1", "r1"])
    }

    @Test("Instructions entries are not archived or displayed")
    func testInstructionsAreNotArchived() {
        var display = ConversationDisplay()
        display.archive(from: [instructions("inst1"), prompt("p1"), response("r1")])

        #expect(display.archivedEntries.map(\.id) == ["p1", "r1"])

        let displayed = display.displayedEntries(with: [instructions("inst2"), prompt("p2")])
        #expect(displayed.map(\.id) == ["p1", "r1", "p2"])
    }

    @Test("Merging archived entries with the live transcript does not duplicate entries")
    func testMergeDeDuplicatesByID() {
        var display = ConversationDisplay()
        let p1 = prompt("p1")
        let r1 = response("r1")
        let p2 = prompt("p2")
        display.archive(from: [p1, r1])
        // Archiving the same entries again must not duplicate them
        display.archive(from: [p1, r1, p2])

        let liveResponse = response("r2")
        let displayed = display.displayedEntries(with: [instructions("inst"), r1, p2, liveResponse])

        #expect(displayed.map(\.id) == ["p1", "r1", "p2", "r2"])
    }

    @Test("Archived entries appear before live entries in chronological order")
    func testArchivedEntriesPrecedeLiveEntries() {
        var display = ConversationDisplay()
        display.archive(from: [prompt("p1"), response("r1")])

        let displayed = display.displayedEntries(with: [prompt("p2"), response("r2")])

        #expect(displayed.map(\.id) == ["p1", "r1", "p2", "r2"])
    }
}
