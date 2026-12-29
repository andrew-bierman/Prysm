//
//  ConversationDisplay.swift
//  Prysm
//

import Foundation
import FoundationModels

/// Holds conversation entries archived from replaced model sessions so the chat
/// UI keeps showing the conversation after the context window is trimmed or
/// summarised. This is display state only; what is sent to the model is
/// unchanged.
struct ConversationDisplay {

    private(set) var archivedEntries: [Transcript.Entry] = []

    /// Only prompts and responses belong in the visible conversation history.
    static func conversationEntries(in entries: [Transcript.Entry]) -> [Transcript.Entry] {
        entries.filter { isConversationEntry($0) }
    }

    private static func isConversationEntry(_ entry: Transcript.Entry) -> Bool {
        switch entry {
        case .prompt, .response:
            return true
        default:
            return false
        }
    }

    /// Conversation entries up to and including the last response; empty if
    /// there is no response.
    static func answeredEntries(in entries: [Transcript.Entry]) -> [Transcript.Entry] {
        let conversation = conversationEntries(in: entries)
        guard let lastResponse = conversation.lastIndex(where: { isResponse($0) }) else { return [] }
        return Array(conversation[...lastResponse])
    }

    /// Whole recent turns within an estimated token budget: starts at a
    /// prompt, ends at a response, in chronological order.
    static func recentTurns(in entries: [Transcript.Entry], tokenBudget: Int) -> [Transcript.Entry] {
        var newestFirst: [Transcript.Entry] = []
        var tokenCount = 0
        for entry in answeredEntries(in: entries).reversed() {
            tokenCount += entry.estimatedTokenCount
            if tokenCount > tokenBudget { break }
            newestFirst.append(entry)
        }
        // A response whose prompt did not fit would have no context.
        return Array(newestFirst.reversed().drop(while: { isResponse($0) }))
    }

    static func isResponse(_ entry: Transcript.Entry) -> Bool {
        if case .response = entry { return true }
        return false
    }

    /// Archives the conversation entries from an outgoing session's transcript,
    /// skipping entries that are already archived.
    mutating func archive(from entries: [Transcript.Entry]) {
        var seen = Set(archivedEntries.map(\.id))
        for entry in Self.conversationEntries(in: entries) where seen.insert(entry.id).inserted {
            archivedEntries.append(entry)
        }
    }

    /// Archived entries in chronological order followed by the live session
    /// transcript, de-duplicated by entry ID.
    func displayedEntries(with liveEntries: [Transcript.Entry]) -> [Transcript.Entry] {
        var seen = Set<Transcript.Entry.ID>()
        var result: [Transcript.Entry] = []
        for entry in archivedEntries + Self.conversationEntries(in: liveEntries) {
            if seen.insert(entry.id).inserted {
                result.append(entry)
            }
        }
        return result
    }

    /// The prompt and response that `displayedEntries` ends with; nil if it ends
    /// any other way. Reads only the end of the conversation, so that every
    /// message on screen can ask for it.
    func lastTurn(
        with liveEntries: some BidirectionalCollection<Transcript.Entry>
    ) -> (prompt: Transcript.Entry, response: Transcript.Entry)? {
        var newestFirst: [Transcript.Entry] = []
        for entry in liveEntries.reversed() where Self.isConversationEntry(entry) {
            newestFirst.append(entry)
            if newestFirst.count == 2 { break }
        }
        let liveIDs = Set(newestFirst.map(\.id))
        for entry in archivedEntries.reversed() {
            if newestFirst.count == 2 { break }
            if !liveIDs.contains(entry.id) { newestFirst.append(entry) }
        }
        guard newestFirst.count == 2,
              case .response = newestFirst[0],
              case .prompt = newestFirst[1] else { return nil }
        return (prompt: newestFirst[1], response: newestFirst[0])
    }

    /// Takes entries out of the archive. Those in the live session stay there.
    mutating func remove(ids: Set<Transcript.Entry.ID>) {
        archivedEntries.removeAll { ids.contains($0.id) }
    }

    mutating func clear() {
        archivedEntries.removeAll()
    }
}
