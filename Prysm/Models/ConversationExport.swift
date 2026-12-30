//
//  ConversationExport.swift
//  Prysm
//

import CoreTransferable
import Foundation
import UniformTypeIdentifiers

/// A saved chat to share: a Markdown file, or plain text for apps that take
/// only text. The text is put together when it is shared.
nonisolated struct ConversationExport: Transferable, Equatable, Sendable {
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
    private static let apfsFileNameByteBudget = 240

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
        if let ascii = Self.asciiSanitizedFileName(chat.title) {
            return ascii
        }
        return Self.unicodeSanitizedFileName(chat.title)
    }

    /// Single-pass UTF-8 ASCII filename sanitizer avoiding `CharacterSet` splitting, `[String]` allocation,
    /// and canonical NFD string decomposition whenever `title` contains only ASCII bytes (`0x00...0x7F`).
    static func asciiSanitizedFileName(_ title: String) -> String? {
        let utf8 = title.utf8
        guard !utf8.isEmpty else { return "Chat.md" }

        var sanitized: [UInt8] = []
        sanitized.reserveCapacity(min(utf8.count, apfsFileNameByteBudget + 16))

        for byte in utf8 {
            if byte >= 0x80 {
                return nil
            }
            sanitized.append(isASCIIReservedFileNameByte(byte) ? UInt8(ascii: "-") : byte)
        }

        var start = 0
        while start < sanitized.count && isASCIITrimFileNameByte(sanitized[start]) {
            start += 1
        }
        var end = sanitized.count
        while end > start && isASCIITrimFileNameByte(sanitized[end - 1]) {
            end -= 1
        }
        guard start < end else { return "Chat.md" }

        if end - start > apfsFileNameByteBudget {
            end = start + apfsFileNameByteBudget
            while end > start && isASCIITrimFileNameByte(sanitized[end - 1]) {
                end -= 1
            }
            guard start < end else { return "Chat.md" }
        }

        var output = String(decoding: sanitized[start..<end], as: UTF8.self)
        output.append(".md")
        return output
    }

    /// Unicode-general reference sanitizer handling non-ASCII scripts, NFD expansion, and ZWJ emoji clusters.
    static func unicodeSanitizedFileName(_ title: String) -> String {
        let cleaned = title
            .components(separatedBy: reservedFileNameCharacters)
            .joined(separator: "-")
            // A leading dot would hide the file
            .trimmingCharacters(in: trimFileNameCharacters)
        // Stay within APFS's 255-byte decomposed filename limit (leaving room for ".md").
        var remainingBytes = apfsFileNameByteBudget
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
        .trimmingCharacters(in: trimFileNameCharacters)
        return (fitted.isEmpty ? "Chat" : fitted) + ".md"
    }

    private static func isASCIIReservedFileNameByte(_ byte: UInt8) -> Bool {
        if byte < 0x20 || byte == 0x7F {
            return true
        }
        switch byte {
        case UInt8(ascii: "/"), UInt8(ascii: "\\"), UInt8(ascii: ":"),
             UInt8(ascii: "*"), UInt8(ascii: "?"), UInt8(ascii: "\""),
             UInt8(ascii: "<"), UInt8(ascii: ">"), UInt8(ascii: "|"):
            return true
        default:
            return false
        }
    }

    private static func isASCIITrimFileNameByte(_ byte: UInt8) -> Bool {
        byte == UInt8(ascii: ".") || byte == UInt8(ascii: "-") || byte == UInt8(ascii: " ") || byte == UInt8(ascii: "\t")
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
    /// message after it. Scans UTF-8 lines in a single zero-allocation pass using
    /// `CodeFence(openingSlice:)` and `isClosed(bySlice:)`.
    private func closingCodeFence(in text: String) -> String {
        let utf8 = text.utf8
        guard utf8.contains(UInt8(ascii: "`")) || utf8.contains(UInt8(ascii: "~")) else {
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
                if fence.isClosed(bySlice: slice) {
                    openFence = nil
                }
            } else {
                guard slice.utf8.count >= 3,
                      slice.utf8.contains(UInt8(ascii: "`")) || slice.utf8.contains(UInt8(ascii: "~"))
                else {
                    return
                }
                openFence = CodeFence(openingSlice: slice)
            }
        }

        var lineStart = utf8.startIndex
        var cursor = lineStart
        while cursor < utf8.endIndex {
            if utf8[cursor] == 0x0A {
                let lineEnd: String.Index
                if cursor > lineStart {
                    let before = utf8.index(before: cursor)
                    lineEnd = utf8[before] == 0x0D ? before : cursor
                } else {
                    lineEnd = cursor
                }
                scanLine(text[lineStart..<lineEnd])
                lineStart = utf8.index(after: cursor)
            }
            cursor = utf8.index(after: cursor)
        }
        scanLine(text[lineStart..<utf8.endIndex])

        guard let openFence else { return text }
        return text + "\n" + openFence.indentation + openFence.marker
    }
}
