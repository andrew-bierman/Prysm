//
//  ConversationExport.swift
//  Prysm
//

import CoreTransferable
import Foundation
import UniformTypeIdentifiers

/// A saved chat to share: a Markdown file, or plain text for apps that take
/// only text. The text is put together when it is shared.
nonisolated struct ConversationExport: Transferable {
    let chat: StoredChat

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: UTType("net.daringfireball.markdown") ?? .plainText) { export in
            Data(export.markdown.utf8)
        }
        .suggestedFileName { $0.fileName }

        ProxyRepresentation(exporting: \.plainText)
    }
}

nonisolated extension ConversationExport {
    var markdown: String {
        let messages = chat.messages.map { message in
            "**\(speaker(of: message))**\n\n\(closingCodeFence(in: message.text))"
        }
        return (["# \(chat.title)", date] + messages).joined(separator: "\n\n") + "\n"
    }

    var plainText: String {
        let messages = chat.messages.map { "\(speaker(of: $0)):\n\($0.text)" }
        return (["\(chat.title)\n\(date)"] + messages).joined(separator: "\n\n") + "\n"
    }

    /// The title without characters that file systems reserve.
    var fileName: String {
        var controls = CharacterSet.controlCharacters
        // Keep Zero Width Non-Joiner / Joiner intact so multi-scalar ZWJ emoji and scripts stay whole.
        controls.remove(charactersIn: "\u{200C}\u{200D}")
        let reserved = CharacterSet(charactersIn: "/\\:*?\"<>|").union(controls).union(.newlines)
        let trimChars = CharacterSet(charactersIn: ".-").union(.whitespaces)
        let cleaned = chat.title
            .components(separatedBy: reserved)
            .joined(separator: "-")
            // A leading dot would hide the file
            .trimmingCharacters(in: trimChars)
        // Stay within APFS's 255-byte decomposed filename limit (leaving room for ".md").
        var remainingBytes = 240
        let fitted = cleaned.prefix { character in
            remainingBytes -= String(character).decomposedStringWithCanonicalMapping.utf8.count
            return remainingBytes >= 0
        }
        .trimmingCharacters(in: trimChars)
        return (fitted.isEmpty ? "Chat" : fitted) + ".md"
    }

    private var date: String {
        chat.created.formatted(date: .long, time: .shortened)
    }

    private func speaker(of message: StoredMessage) -> String {
        switch message.role {
        case .user: "You"
        case .assistant: "Prysm"
        }
    }

    /// A stopped answer can end inside a code block, which would take in every
    /// message after it. Scans lines in a single pass without creating an
    /// intermediate normalized string or line array.
    private func closingCodeFence(in text: String) -> String {
        guard text.utf8.contains(UInt8(ascii: "`")) || text.utf8.contains(UInt8(ascii: "~")) else {
            return text
        }

        var openFence: CodeFence?
        func scanLine(_ slice: Substring) {
            if let fence = openFence {
                guard slice.utf8.count >= fence.marker.utf8.count,
                      let fenceByte = fence.marker.utf8.first,
                      slice.utf8.contains(fenceByte)
                else {
                    return
                }
                if fence.isClosed(by: String(slice)) {
                    openFence = nil
                }
            } else {
                guard slice.utf8.count >= 3,
                      slice.utf8.contains(UInt8(ascii: "`")) || slice.utf8.contains(UInt8(ascii: "~"))
                else {
                    return
                }
                openFence = CodeFence(opening: String(slice))
            }
        }

        let scalars = text.unicodeScalars
        var lineStart = scalars.startIndex
        var cursor = lineStart
        while cursor < scalars.endIndex {
            if scalars[cursor] == "\n" {
                var lineEnd = cursor
                if lineEnd > lineStart {
                    let before = scalars.index(before: lineEnd)
                    if scalars[before] == "\r" {
                        lineEnd = before
                    }
                }
                scanLine(text[lineStart..<lineEnd])
                lineStart = scalars.index(after: cursor)
            }
            cursor = scalars.index(after: cursor)
        }
        scanLine(text[lineStart..<scalars.endIndex])

        guard let openFence else { return text }
        return text + "\n" + openFence.indentation + openFence.marker
    }
}
