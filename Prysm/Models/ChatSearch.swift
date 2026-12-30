//
//  ChatSearch.swift
//  Prysm
//

import Foundation

/// A chat that a search found.
nonisolated struct ChatSearchResult: Equatable, Sendable {
    let chatID: UUID
    /// The matching passage of a message, on one line. Nil if only the title
    /// matches, or if the passage would just repeat the title.
    let snippet: String?
}

/// Finds saved chats and the passages that match. Follows the same rules as
/// `ChatLibrary.chats(matching:)`.
nonisolated enum ChatSearch {
    /// Both count characters, without the ellipses.
    private static let maximumSnippetLength = 120
    private static let maximumLengthBeforeMatch = 30

    /// Chats whose title or messages contain `text`, ignoring case and accents,
    /// in the order of `chats`. Blank text matches nothing.
    static func results(for text: String, in chats: [StoredChat]) -> [ChatSearchResult] {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        return chats.compactMap { result(for: query, in: $0) }
    }

    /// The same results, found off the main actor. Nil if the task was cancelled.
    @concurrent
    static func resultsInBackground(for text: String, in chats: [StoredChat]) async -> [ChatSearchResult]? {
        var found: [ChatSearchResult] = []
        for chat in chats {
            guard !Task.isCancelled else { return nil }
            found += results(for: text, in: [chat])
        }
        return Task.isCancelled ? nil : found
    }

    private static func result(for query: String, in chat: StoredChat) -> ChatSearchResult? {
        var isMatch = firstMatch(of: query, in: chat.title) != nil
        for message in chat.messages {
            guard let match = firstMatch(of: query, in: message.text) else { continue }
            isMatch = true
            // A chat is named after its first message, so that one often adds nothing
            let passage = snippet(of: message.text, from: match.lowerBound)
            if passage != chat.title {
                return ChatSearchResult(chatID: chat.id, snippet: passage)
            }
        }
        return isMatch ? ChatSearchResult(chatID: chat.id, snippet: nil) : nil
    }

    private static func firstMatch(of query: String, in text: String) -> Range<String.Index>? {
        text.range(of: query, options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
    }

    /// The text around a match, with an ellipsis on each side that was shortened.
    private static func snippet(of text: String, from matchStart: String.Index) -> String {
        // Foundation can match a part of a character, such as one person of a family emoji
        var start = matchStart
        while String.Index(start, within: text) == nil {
            start = text.unicodeScalars.index(before: start)
        }

        let before = collapsingWhitespace(in: text[..<start]).drop(while: \.isWhitespace)
        var leading = String(before)
        if before.count > maximumLengthBeforeMatch {
            leading = "…\(before.suffix(maximumLengthBeforeMatch).drop(while: \.isWhitespace))"
        }

        let rest = trimmingEnd(of: collapsingWhitespace(in: text[start...]))
        let available = maximumSnippetLength - min(before.count, maximumLengthBeforeMatch)
        guard rest.count > available else { return leading + rest }
        return leading + trimmingEnd(of: String(rest.prefix(available))) + "…"
    }

    /// Turns every run of spaces and line breaks into one space.
    private static func collapsingWhitespace(in text: Substring) -> String {
        var result = ""
        var endsInSpace = false
        for character in text {
            if !character.isWhitespace {
                result.append(character)
            } else if !endsInSpace {
                result.append(" ")
            }
            endsInSpace = character.isWhitespace
        }
        return result
    }

    private static func trimmingEnd(of text: String) -> String {
        guard let last = text.lastIndex(where: { !$0.isWhitespace }) else { return "" }
        return String(text[...last])
    }
}
