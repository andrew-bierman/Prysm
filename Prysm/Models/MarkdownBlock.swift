//
//  MarkdownBlock.swift
//  Prysm
//

import Foundation

/// A part of a message that is laid out on its own.
enum MarkdownBlock: Equatable {
    /// Text whose inline formatting has not been read yet. Tables stay as typed.
    case text(String)
    case heading(level: Int, text: String)
    /// `level` is 0 for the outermost list.
    case listItem(level: Int, marker: String, text: String)
    case codeBlock(language: String?, code: String)
}

/// The line that opens a code block.
nonisolated struct CodeFence {
    /// What the block's other lines start with. For a fence that follows a list
    /// marker, it is as wide as the marker.
    let indentation: String
    let marker: Substring
    let language: String?
    private let fenceChar: Character

    /// Nil when the line does not open a code block.
    init?(opening line: String) {
        // With more backticks on the line, it is code within a sentence
        let backtickPattern = #/([ \t]*)((?:[-*+]|[0-9]{1,9}[.)])[ \t]+)?(`{3,})([^`]*)/#
        let tildePattern = #/([ \t]*)((?:[-*+]|[0-9]{1,9}[.)])[ \t]+)?(~{3,})(.*)/#
        if let match = line.wholeMatch(of: backtickPattern) {
            indentation = match.1 + String(repeating: " ", count: match.2?.count ?? 0)
            marker = match.3
            fenceChar = "`"
            let info = match.4.trimmingCharacters(in: .whitespaces)
            language = info.isEmpty ? nil : info
        } else if let match = line.wholeMatch(of: tildePattern) {
            indentation = match.1 + String(repeating: " ", count: match.2?.count ?? 0)
            marker = match.3
            fenceChar = "~"
            let info = match.4.trimmingCharacters(in: .whitespaces)
            language = info.isEmpty ? nil : info
        } else {
            return nil
        }
    }

    /// Code can hold shorter fences, and fences that name a language.
    func isClosed(by line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        return trimmed.count >= marker.count && trimmed.allSatisfy { $0 == fenceChar }
    }

    /// The line without the indentation that it shares with the fence.
    func code(in line: String) -> String {
        let shared = line.prefix(indentation.count).prefix { $0 == " " || $0 == "\t" }
        return String(line.dropFirst(shared.count))
    }
}

private final class MarkdownCacheBox<Value>: NSObject {
    let value: Value
    init(_ value: Value) { self.value = value }
}

/// Bounded in-memory cache avoiding repeated block and inline Markdown parsing during scroll and streaming updates.
enum MarkdownRenderCache {
    private static let maxCachedCharacters = 65_536

    nonisolated(unsafe) private static let blocksCache: NSCache<NSString, MarkdownCacheBox<[MarkdownBlock]>> = {
        let cache = NSCache<NSString, MarkdownCacheBox<[MarkdownBlock]>>()
        cache.countLimit = 256
        return cache
    }()

    nonisolated(unsafe) private static let inlineCache: NSCache<NSString, MarkdownCacheBox<AttributedString>> = {
        let cache = NSCache<NSString, MarkdownCacheBox<AttributedString>>()
        cache.countLimit = 512
        return cache
    }()

    static func blocks(for content: String) -> [MarkdownBlock]? {
        guard content.utf16.count <= maxCachedCharacters else { return nil }
        return blocksCache.object(forKey: content as NSString)?.value
    }

    static func storeBlocks(_ blocks: [MarkdownBlock], for content: String) {
        guard content.utf16.count <= maxCachedCharacters else { return }
        blocksCache.setObject(MarkdownCacheBox(blocks), forKey: content as NSString)
    }

    static func inline(for text: String) -> AttributedString? {
        guard text.utf16.count <= maxCachedCharacters else { return nil }
        return inlineCache.object(forKey: text as NSString)?.value
    }

    static func storeInline(_ attributed: AttributedString, for text: String) {
        guard text.utf16.count <= maxCachedCharacters else { return }
        inlineCache.setObject(MarkdownCacheBox(attributed), forKey: text as NSString)
    }
}

enum MarkdownRenderer {
    /// Splits a message into blocks. A code fence that is still open, as it is
    /// while an answer arrives, runs to the end.
    static func parseBlocks(from content: String) -> [MarkdownBlock] {
        if let cached = MarkdownRenderCache.blocks(for: content) {
            return cached
        }
        let lines = content
            .replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n")

        var blocks: [MarkdownBlock] = []
        var textLines: [String] = []
        var codeLines: [String] = []
        var openFence: CodeFence?
        /// Indentation of each list that the current line may belong to.
        var listIndents: [Int] = []

        func endText() {
            let isBlank = { (line: String) in line.allSatisfy(\.isWhitespace) }
            // The layout puts space between blocks, so blank lines there would double it
            let text = textLines.drop(while: isBlank).reversed().drop(while: isBlank).reversed()
            if !text.isEmpty {
                blocks.append(.text(text.joined(separator: "\n")))
            }
            textLines = []
        }

        func endCode() {
            guard let fence = openFence else { return }
            blocks.append(.codeBlock(language: fence.language, code: codeLines.joined(separator: "\n")))
            codeLines = []
            openFence = nil
        }

        func addListItem(marker: String, text: String, in line: String) {
            let indent = indentation(of: line)
            while let last = listIndents.last, last > indent {
                listIndents.removeLast()
            }
            if listIndents.last != indent {
                listIndents.append(indent)
            }
            blocks.append(.listItem(level: listIndents.count - 1, marker: marker, text: text))
        }

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if let fence = openFence {
                if fence.isClosed(by: line) {
                    endCode()
                } else {
                    codeLines.append(fence.code(in: line))
                }
            } else if let fence = CodeFence(opening: line) {
                endText()
                if let (marker, _) = listItem(in: trimmed) {
                    addListItem(marker: marker, text: "", in: line)
                }
                openFence = fence
            } else if let (level, text) = heading(in: trimmed) {
                endText()
                listIndents = []
                blocks.append(.heading(level: level, text: text))
            } else if let (marker, text) = listItem(in: trimmed) {
                endText()
                addListItem(marker: marker, text: text, in: line)
            } else if !trimmed.isEmpty, indentation(of: line) >= 2, textLines.isEmpty,
                      case .listItem(let level, let marker, let text) = blocks.last {
                // An indented line goes on with the item above it
                blocks[blocks.count - 1] = .listItem(level: level, marker: marker, text: text + "\n" + trimmed)
            } else {
                if !trimmed.isEmpty {
                    listIndents = []
                }
                textLines.append(line)
            }
        }
        endCode()
        endText()
        MarkdownRenderCache.storeBlocks(blocks, for: content)
        return blocks
    }

    private static func heading(in line: String) -> (level: Int, text: String)? {
        let level = line.prefix { $0 == "#" }.count
        guard (1...6).contains(level) else { return nil }
        let rest = line.dropFirst(level)
        guard rest.first?.isWhitespace == true else { return nil }
        let text = rest.trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? nil : (level, text)
    }

    private static func listItem(in line: String) -> (marker: String, text: String)? {
        let marker: String
        let rest: Substring
        if let first = line.first, "-*+".contains(first) {
            marker = "•"
            rest = line.dropFirst()
        } else {
            let digits = line.prefix { $0.isASCII && $0.isNumber }
            let afterDigits = line.dropFirst(digits.count)
            guard (1...9).contains(digits.count), let end = afterDigits.first, ".)".contains(end) else { return nil }
            marker = "\(digits)\(end)"
            rest = afterDigits.dropFirst()
        }
        guard rest.first?.isWhitespace == true else { return nil }
        let text = rest.trimmingCharacters(in: .whitespaces)
        // Lines such as "- - -" are dividers
        guard text.contains(where: { !"-*+ ".contains($0) }) else { return nil }
        return (marker, text)
    }

    private static func indentation(of line: String) -> Int {
        line.prefix { $0 == " " || $0 == "\t" }.reduce(0) { $0 + ($1 == "\t" ? 4 : 1) }
    }
}
