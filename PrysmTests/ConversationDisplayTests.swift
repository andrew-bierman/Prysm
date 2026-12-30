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

    // MARK: - Removing entries

    @Test("Removed entries leave the archive and the others keep their order")
    func testRemoveEntries() {
        var display = ConversationDisplay()
        display.archive(from: [prompt("p1"), response("r1"), prompt("p2"), response("r2")])

        display.remove(ids: ["p2", "r2", "unknown"])
        #expect(display.archivedEntries.map(\.id) == ["p1", "r1"])

        display.remove(ids: [])
        #expect(display.archivedEntries.map(\.id) == ["p1", "r1"])
    }

    @Test("Removing entries does not hide them while they are in the live session")
    func testRemoveKeepsLiveEntries() {
        var display = ConversationDisplay()
        let turn = [prompt("p1"), response("r1")]
        display.archive(from: turn)

        display.remove(ids: ["p1", "r1"])

        #expect(display.displayedEntries(with: turn).map(\.id) == ["p1", "r1"])
        #expect(display.displayedEntries(with: []).isEmpty)
    }

    // MARK: - Last turn

    private func lastTurnIDs(_ display: ConversationDisplay, with live: [Transcript.Entry]) -> [String]? {
        display.lastTurn(with: live).map { [$0.prompt.id, $0.response.id] }
    }

    @Test("The last turn comes from the live session, or else from the archive")
    func testLastTurn() {
        var display = ConversationDisplay()
        #expect(lastTurnIDs(display, with: [instructions("inst")]) == nil)
        #expect(lastTurnIDs(display, with: [prompt("p1"), response("r1")]) == ["p1", "r1"])

        let archived = [prompt("p1"), response("r1"), prompt("p2"), response("r2")]
        display.archive(from: archived)
        #expect(lastTurnIDs(display, with: [instructions("inst")]) == ["p2", "r2"])
        #expect(lastTurnIDs(display, with: [instructions("inst"), prompt("p3"), response("r3")]) == ["p3", "r3"])
        // A restored chat has its recent turns in both places
        #expect(lastTurnIDs(display, with: Array(archived.suffix(2))) == ["p2", "r2"])
        #expect(lastTurnIDs(display, with: Array(archived.suffix(1))) == ["p2", "r2"])
    }

    @Test("There is no last turn when the conversation does not end with a prompt and its response")
    func testNoLastTurn() {
        var display = ConversationDisplay()
        #expect(lastTurnIDs(display, with: [response("r1")]) == nil)
        #expect(lastTurnIDs(display, with: [prompt("p1"), response("r1"), prompt("p2")]) == nil)
        #expect(lastTurnIDs(display, with: [prompt("p1"), response("r1"), response("r2")]) == nil)

        display.archive(from: [prompt("p1"), response("r1")])
        #expect(lastTurnIDs(display, with: [prompt("p2")]) == nil)
    }

    // MARK: - Answered entries

    @Test("Answered entries end at the last response")
    func testAnsweredEntries() {
        let entries = [
            instructions("inst"), prompt("p1"), response("r1"), prompt("p2"), response("r2"), prompt("p3")
        ]

        #expect(ConversationDisplay.answeredEntries(in: entries).map(\.id) == ["p1", "r1", "p2", "r2"])
        #expect(ConversationDisplay.answeredEntries(in: [instructions("inst"), prompt("p1")]).isEmpty)
        #expect(ConversationDisplay.answeredEntries(in: []).isEmpty)
    }

    // MARK: - Recent turns

    private func tokens(_ entries: [Transcript.Entry]) -> Int {
        entries.reduce(0) { $0 + $1.estimatedTokenCount }
    }

    private func recentIDs(_ entries: [Transcript.Entry], budget: Int) -> [String] {
        ConversationDisplay.recentTurns(in: entries, tokenBudget: budget).map(\.id)
    }

    @Test("Recent turns fill the token budget exactly but never exceed it")
    func testRecentTurnsBudgetEdge() {
        let older = [prompt("p1", "First question"), response("r1", "First answer")]
        let newer = [prompt("p2", "Second question"), response("r2", "Second answer")]
        let all = older + newer

        #expect(recentIDs(all, budget: tokens(all)) == ["p1", "r1", "p2", "r2"])
        #expect(recentIDs(all, budget: tokens(all) - 1) == ["p2", "r2"])
        #expect(recentIDs(all, budget: tokens(newer)) == ["p2", "r2"])
        #expect(recentIDs(all, budget: tokens(newer) - 1).isEmpty)
    }

    @Test("Recent turns start at a prompt")
    func testRecentTurnsStartAtPrompt() {
        let longPrompt = prompt("p1", String(repeating: "a", count: 900))
        let rest = [response("r1"), prompt("p2"), response("r2")]

        // r1 fits, but without its prompt it would have no context.
        #expect(recentIDs([longPrompt] + rest, budget: tokens(rest)) == ["p2", "r2"])
    }

    @Test("Recent turns stop at the first entry that does not fit")
    func testRecentTurnsHaveNoGaps() {
        let first = [prompt("p1"), response("r1")]
        let long = [prompt("p2"), response("r2", String(repeating: "a", count: 900))]
        let last = [prompt("p3"), response("r3")]

        // The first turn would fit, but skipping the one between would mislead.
        #expect(recentIDs(first + long + last, budget: tokens(first + last)) == ["p3", "r3"])
    }

    @Test("Recent turns drop an unanswered trailing prompt")
    func testRecentTurnsDropUnansweredPrompt() {
        let entries = [prompt("p1"), response("r1"), prompt("p2")]

        #expect(recentIDs(entries, budget: 1000) == ["p1", "r1"])
        // The dropped prompt does not use up budget either.
        #expect(recentIDs(entries, budget: tokens(Array(entries.prefix(2)))) == ["p1", "r1"])
        #expect(recentIDs([prompt("p1")], budget: 1000).isEmpty)
    }

    @Test("A zero budget keeps no turns")
    func testRecentTurnsZeroBudget() {
        #expect(recentIDs([prompt("p1"), response("r1")], budget: 0).isEmpty)
    }

    @Test("Long instructions do not use up the budget for recent turns")
    func testRecentTurnsIgnoreInstructions() {
        // A trimmed session carries earlier history in its instructions, which
        // used to push every recent turn out of the next trim.
        let longInstructions = instructions("inst", String(repeating: "a", count: 9000))
        let turns = [prompt("p1"), response("r1"), prompt("p2"), response("r2")]
        #expect(longInstructions.estimatedTokenCount > tokens(turns))

        #expect(recentIDs([longInstructions] + turns, budget: tokens(turns)) == ["p1", "r1", "p2", "r2"])
    }
}
