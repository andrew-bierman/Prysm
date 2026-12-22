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
        entries.filter { entry in
            switch entry {
            case .prompt, .response:
                return true
            default:
                return false
            }
        }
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

    mutating func clear() {
        archivedEntries.removeAll()
    }
}
