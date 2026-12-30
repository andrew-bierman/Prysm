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
    private static let reservedFileNameCharacters: CharacterSet = {
        var controls = CharacterSet.controlCharacters
        // Keep Zero Width Non-Joiner / Joiner intact so multi-scalar ZWJ emoji and scripts stay whole.
        controls.remove(charactersIn: "\u{200C}\u{200D}")
        return CharacterSet(charactersIn: "/\\:*?\"<>|").union(controls).union(.newlines)
    }()

    private static let trimFileNameCharacters = CharacterSet(charactersIn: ".-").union(.whitespaces)

    var markdown: String {
        let formattedDate = date
        var estimatedBytes = chat.title.utf8.count + formattedDate.utf8.count + 16
        for message in chat.messages {
            estimatedBytes += message.text.utf8.count + 24
        }
        var result = ""
        result.reserveCapacity(estimatedBytes)
        result.append("# ")
        result.append(chat.title)
        result.append("\n\n")
        result.append(formattedDate)
        for message in chat.messages {
            result.append("\n\n**")
            result.append(speaker(of: message))
            result.append("**\n\n")
            result.append(closingCodeFence(in: message.text))
        }
        result.append("\n")
        return result
    }

    var plainText: String {
        let formattedDate = date
        var estimatedBytes = chat.title.utf8.count + formattedDate.utf8.count + 16
        for message in chat.messages {
            estimatedBytes += message.text.utf8.count + 16
        }
        var result = ""
        result.reserveCapacity(estimatedBytes)
        result.append(chat.title)
        result.append("\n")
        result.append(formattedDate)
        for message in chat.messages {
            result.append("\n\n")
            result.append(speaker(of: message))
            result.append(":\n")
            result.append(message.text)
        }
        result.append("\n")
        return result
    }

    /// The title without characters that file systems reserve.
    var fileName: String {
        let cleaned = chat.title
            .components(separatedBy: Self.reservedFileNameCharacters)
            .joined(separator: "-")
            // A leading dot would hide the file
            .trimmingCharacters(in: Self.trimFileNameCharacters)
        // Stay within APFS's 255-byte decomposed filename limit (leaving room for ".md").
        var remainingBytes = 240
        let fitted = cleaned.prefix { character in
            let byteCount: Int
            if character.isASCII && character.unicodeScalars.count == 1 {
                byteCount = 1
            } else {
                byteCount = String(character).decomposedStringWithCanonicalMapping.utf8.count
            }
            remainingBytes -= byteCount
            return remainingBytes >= 0
        }
        .trimmingCharacters(in: Self.trimFileNameCharacters)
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
