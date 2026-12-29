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
        let reserved = CharacterSet(charactersIn: "/\\:*?\"<>|").union(.controlCharacters).union(.newlines)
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
    /// message after it.
    private func closingCodeFence(in text: String) -> String {
        var openFence: CodeFence?
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        for line in normalized.components(separatedBy: "\n") {
            if let fence = openFence {
                if fence.isClosed(by: line) { openFence = nil }
            } else {
                openFence = CodeFence(opening: line)
            }
        }
        guard let openFence else { return text }
        return text + "\n" + openFence.indentation + openFence.marker
    }
}
