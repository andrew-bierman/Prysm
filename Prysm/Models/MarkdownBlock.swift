//
//  MarkdownBlock.swift
//  Prysm
//

import Foundation

/// A part of a message that is laid out on its own.
nonisolated enum MarkdownBlock: Equatable, Sendable {
    /// Text whose inline formatting has not been read yet. Tables stay as typed.
    case text(String)
    case heading(level: Int, text: String)
    /// `level` is 0 for the outermost list.
    case listItem(level: Int, marker: String, text: String)
    case codeBlock(language: String?, code: String)
}

/// A parsed GitHub-Flavored Markdown pipe table inside a `.text` block.
nonisolated struct MarkdownTable: Equatable, Sendable {
    nonisolated enum ColumnAlignment: Equatable, Sendable {
        case leading
        case center
        case trailing
    }

    let headers: [String]
    let alignments: [ColumnAlignment]
    let rows: [[String]]
}

/// GitHub-style blockquote alert callout kinds (`> [!NOTE]`, `> [!WARNING]`, etc.).
nonisolated enum MarkdownCalloutKind: String, CaseIterable, Equatable, Sendable {
    case note = "NOTE"
    case tip = "TIP"
    case important = "IMPORTANT"
    case warning = "WARNING"
    case caution = "CAUTION"

    var title: String {
        switch self {
        case .note: "Note"
        case .tip: "Tip"
        case .important: "Important"
        case .warning: "Warning"
        case .caution: "Caution"
        }
    }

    var systemImage: String {
        switch self {
        case .note: "info.circle"
        case .tip: "lightbulb"
        case .important: "exclamationmark.bubble"
        case .warning: "exclamationmark.triangle"
        case .caution: "exclamationmark.octagon"
        }
    }
}

/// Rich sub-blocks extracted from a `.text` block for table and blockquote layout.
nonisolated enum MarkdownTextSegment: Equatable, Sendable {
    case paragraph(String)
    case blockquote(kind: MarkdownCalloutKind?, text: String)
    case table(MarkdownTable)
}

/// The line that opens a code block.
nonisolated struct CodeFence: Sendable {
    /// What the block's other lines start with. For a fence that follows a list
    /// marker, it is as wide as the marker.
    let indentation: String
    let marker: Substring
    let language: String?
    private let fenceChar: Character

    /// Nil when the line does not open a code block.
    init?(opening line: String) {
        let leadingWS = line.prefix { $0 == " " || $0 == "\t" }
        var rest = line.dropFirst(leadingWS.count)
        var listPrefixCount = 0

        if let first = rest.first {
            var afterMarker: Substring?
            if first == "-" || first == "*" || first == "+" {
                afterMarker = rest.dropFirst()
            } else if first.isASCII && first.isNumber {
                let digits = rest.prefix { $0.isASCII && $0.isNumber }
                if (1...9).contains(digits.count) {
                    let afterDigits = rest.dropFirst(digits.count)
                    if let punct = afterDigits.first, punct == "." || punct == ")" {
                        afterMarker = afterDigits.dropFirst()
                    }
                }
            }
            if let afterMarker, let ws = afterMarker.first, ws == " " || ws == "\t" {
                let afterWS = afterMarker.drop { $0 == " " || $0 == "\t" }
                if let fenceStart = afterWS.first, fenceStart == "`" || fenceStart == "~" {
                    listPrefixCount = rest.count - afterWS.count
                    rest = afterWS
                }
            }
        }

        guard let char = rest.first, char == "`" || char == "~" else {
            return nil
        }
        let fenceRun = rest.prefix { $0 == char }
        guard fenceRun.count >= 3 else {
            return nil
        }
        let tail = rest.dropFirst(fenceRun.count)
        // With more backticks on the line, it is code within a sentence
        if char == "`", tail.contains("`") {
            return nil
        }

        indentation = String(leadingWS) + String(repeating: " ", count: listPrefixCount)
        marker = fenceRun
        fenceChar = char
        let info = tail.trimmingCharacters(in: .whitespaces)
        language = info.isEmpty ? nil : info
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

private nonisolated final class MarkdownCacheBox<Value>: NSObject {
    let value: Value
    init(_ value: Value) { self.value = value }
}

private nonisolated final class SendableCacheHolder<Value>: @unchecked Sendable {
    let cache: NSCache<NSString, MarkdownCacheBox<Value>>

    init(countLimit: Int, totalCostLimit: Int) {
        let cache = NSCache<NSString, MarkdownCacheBox<Value>>()
        cache.countLimit = countLimit
        cache.totalCostLimit = totalCostLimit
        self.cache = cache
    }
}

/// Bounded in-memory cache avoiding repeated block and inline Markdown parsing during scroll and streaming updates.
nonisolated enum MarkdownRenderCache {
    private static let maxCachedCharacters = 65_536
    private static let defaultByteBudget = 8 * 1024 * 1024

    private static let blocksHolder = SendableCacheHolder<[MarkdownBlock]>(
        countLimit: 256,
        totalCostLimit: defaultByteBudget
    )
    private static let segmentsHolder = SendableCacheHolder<[MarkdownTextSegment]>(
        countLimit: 256,
        totalCostLimit: defaultByteBudget
    )
    private static let inlineHolder = SendableCacheHolder<AttributedString>(
        countLimit: 512,
        totalCostLimit: defaultByteBudget
    )
    private static let streamingInlineHolder = SendableCacheHolder<AttributedString>(
        countLimit: 128,
        totalCostLimit: 2 * 1024 * 1024
    )

    static func blocks(for content: String) -> [MarkdownBlock]? {
        guard content.utf16.count <= maxCachedCharacters else { return nil }
        return blocksHolder.cache.object(forKey: content as NSString)?.value
    }

    static func storeBlocks(_ blocks: [MarkdownBlock], for content: String) {
        guard content.utf16.count <= maxCachedCharacters else { return }
        blocksHolder.cache.setObject(MarkdownCacheBox(blocks), forKey: content as NSString, cost: content.utf8.count)
    }

    static func segments(for text: String) -> [MarkdownTextSegment]? {
        guard text.utf16.count <= maxCachedCharacters else { return nil }
        return segmentsHolder.cache.object(forKey: text as NSString)?.value
    }

    static func storeSegments(_ segments: [MarkdownTextSegment], for text: String) {
        guard text.utf16.count <= maxCachedCharacters else { return }
        segmentsHolder.cache.setObject(MarkdownCacheBox(segments), forKey: text as NSString, cost: text.utf8.count)
    }

    static func inline(for text: String, repairStreaming: Bool = false) -> AttributedString? {
        guard text.utf16.count <= maxCachedCharacters else { return nil }
        let holder = repairStreaming ? streamingInlineHolder : inlineHolder
        return holder.cache.object(forKey: text as NSString)?.value
    }

    static func storeInline(_ attributed: AttributedString, for text: String, repairStreaming: Bool = false) {
        guard text.utf16.count <= maxCachedCharacters else { return }
        let holder = repairStreaming ? streamingInlineHolder : inlineHolder
        holder.cache.setObject(MarkdownCacheBox(attributed), forKey: text as NSString, cost: text.utf8.count)
    }
}

nonisolated enum MarkdownRenderer {
    /// Splits a message into blocks. A code fence that is still open, as it is
    /// while an answer arrives, runs to the end.
    static func parseBlocks(from content: String) -> [MarkdownBlock] {
        guard !content.isEmpty else { return [] }
        if let cached = MarkdownRenderCache.blocks(for: content) {
            return cached
        }
        let lines = splitLines(content)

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

    /// Splits a `.text` block into prose paragraphs, blockquotes/callouts, and GFM pipe tables.
    static func parseTextSegments(from text: String) -> [MarkdownTextSegment] {
        guard !text.isEmpty else { return [] }
        let hasPipe = text.utf8.contains(UInt8(ascii: "|"))
        let hasQuote = text.utf8.contains(UInt8(ascii: ">"))
        if !hasPipe && !hasQuote {
            return [.paragraph(text)]
        }
        if let cached = MarkdownRenderCache.segments(for: text) {
            return cached
        }

        let lines = splitLines(text)
        var segments: [MarkdownTextSegment] = []
        var paragraphBuffer: [String] = []

        func flushParagraph() {
            let isBlank = { (line: String) in line.allSatisfy(\.isWhitespace) }
            let trimmed = paragraphBuffer.drop(while: isBlank).reversed().drop(while: isBlank).reversed()
            if !trimmed.isEmpty {
                segments.append(.paragraph(trimmed.joined(separator: "\n")))
            }
            paragraphBuffer.removeAll()
        }

        var index = 0
        while index < lines.count {
            let line = lines[index]
            let trimmedLeading = line.drop { $0 == " " || $0 == "\t" }

            if hasQuote, trimmedLeading.first == ">" {
                flushParagraph()
                var quoteLines: [String] = []
                while index < lines.count {
                    let candidate = lines[index].drop { $0 == " " || $0 == "\t" }
                    guard candidate.first == ">" else { break }
                    var stripped = candidate.dropFirst()
                    if stripped.first == " " {
                        stripped = stripped.dropFirst()
                    }
                    quoteLines.append(String(stripped))
                    index += 1
                }
                if let first = quoteLines.first, let callout = parseCalloutHeader(first) {
                    let body = quoteLines.dropFirst().joined(separator: "\n")
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    segments.append(.blockquote(kind: callout, text: body))
                } else {
                    segments.append(.blockquote(kind: nil, text: quoteLines.joined(separator: "\n")))
                }
                continue
            }

            if hasPipe,
               index + 1 < lines.count,
               let headers = parsePipeRow(line),
               let alignments = parseTableDelimiterRow(lines[index + 1], expectedColumns: headers.count) {
                flushParagraph()
                index += 2
                var rows: [[String]] = []
                while index < lines.count {
                    let candidateTrimmed = lines[index].drop { $0 == " " || $0 == "\t" }
                    if candidateTrimmed.first == ">" { break }
                    guard let rawCells = parsePipeRow(lines[index]) else { break }
                    var normalized = Array(rawCells.prefix(headers.count))
                    if normalized.count < headers.count {
                        normalized.append(contentsOf: Array(repeating: "", count: headers.count - normalized.count))
                    }
                    rows.append(normalized)
                    index += 1
                }
                segments.append(.table(MarkdownTable(headers: headers, alignments: alignments, rows: rows)))
                continue
            }

            paragraphBuffer.append(line)
            index += 1
        }

        flushParagraph()
        MarkdownRenderCache.storeSegments(segments, for: text)
        return segments
    }

    /// Temporarily closes unterminated inline emphasis, code spans, and link destinations on
    /// the active trailing line of a streaming message without altering completed lines.
    static func repairStreamingInline(_ text: String) -> String {
        guard !text.isEmpty else { return text }

        let scalars = text.unicodeScalars
        let lastNewline = scalars.lastIndex(of: "\n")
        let lastLineStart = lastNewline.map { scalars.index(after: $0) } ?? text.startIndex
        let rawLastLine = text[lastLineStart...]
        let hasTrailingCR = rawLastLine.utf8.last == UInt8(ascii: "\r")
        let lastLine = hasTrailingCR ? String(rawLastLine.dropLast()) : String(rawLastLine)
        guard !lastLine.isEmpty else { return text }

        let chars = Array(lastLine)
        var openCodeBackticks: Int?
        var stack: [(token: String, hasNonWhitespaceContent: Bool)] = []
        var openLinkParenDepth = 0
        var sawBracketOpen = false

        var idx = 0
        while idx < chars.count {
            let ch = chars[idx]

            if let openRun = openCodeBackticks {
                if ch == "`" {
                    let run = backtickRunLength(in: chars, at: idx)
                    if run == openRun {
                        openCodeBackticks = nil
                    }
                    idx += run
                } else {
                    idx += 1
                }
                continue
            }

            if ch == "\\" {
                if let last = stack.indices.last {
                    stack[last].hasNonWhitespaceContent = true
                }
                idx += 2
                continue
            }

            if ch == "`" {
                let run = backtickRunLength(in: chars, at: idx)
                openCodeBackticks = run
                if let last = stack.indices.last {
                    stack[last].hasNonWhitespaceContent = true
                }
                idx += run
                continue
            }

            if ch == "[" {
                sawBracketOpen = true
            } else if ch == "]" {
                if sawBracketOpen, idx + 1 < chars.count, chars[idx + 1] == "(" {
                    openLinkParenDepth += 1
                    sawBracketOpen = false
                    idx += 2
                    continue
                }
                sawBracketOpen = false
            } else if ch == "(", openLinkParenDepth > 0 {
                openLinkParenDepth += 1
            } else if ch == ")", openLinkParenDepth > 0 {
                openLinkParenDepth -= 1
            }

            if openLinkParenDepth == 0, let token = matchInlineDelimiter(in: chars, at: idx) {
                let prevChar: Character? = idx > 0 ? chars[idx - 1] : nil
                let nextIdx = idx + token.count
                let nextChar: Character? = nextIdx < chars.count ? chars[nextIdx] : nil

                if let matchIdx = stack.lastIndex(where: { $0.token == token }) {
                    stack.removeSubrange(matchIdx...)
                } else if let last = stack.last, token.count > last.token.count, token.hasPrefix(last.token) {
                    stack.removeLast()
                    idx += last.token.count
                    continue
                } else if isValidInlineOpener(token: token, prevChar: prevChar, nextChar: nextChar) {
                    stack.append((token: token, hasNonWhitespaceContent: false))
                } else if let last = stack.indices.last {
                    stack[last].hasNonWhitespaceContent = true
                }
                idx += token.count
                continue
            }

            if !ch.isWhitespace {
                for sIdx in stack.indices {
                    stack[sIdx].hasNonWhitespaceContent = true
                }
            }
            idx += 1
        }

        var suffix = ""
        if let openRun = openCodeBackticks {
            if chars.last == "`" {
                suffix += " "
            }
            suffix += String(repeating: "`", count: openRun)
        }
        if openLinkParenDepth > 0 {
            suffix += String(repeating: ")", count: openLinkParenDepth)
        }
        for item in stack.reversed() where item.hasNonWhitespaceContent {
            suffix += item.token
        }

        guard !suffix.isEmpty else { return text }
        if hasTrailingCR {
            return String(text.dropLast()) + suffix + "\r"
        }
        return text + suffix
    }

    /// Splits LF and CRLF lines in one pass without creating an intermediate normalized string copy.
    private static func splitLines(_ content: String) -> [String] {
        let scalars = content.unicodeScalars
        var lines: [String] = []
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
                lines.append(String(content[lineStart..<lineEnd]))
                lineStart = scalars.index(after: cursor)
            }
            cursor = scalars.index(after: cursor)
        }
        lines.append(String(content[lineStart..<scalars.endIndex]))
        return lines
    }

    private static func parseCalloutHeader(_ firstLine: String) -> MarkdownCalloutKind? {
        let trimmed = firstLine.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("[!"), trimmed.hasSuffix("]") else { return nil }
        let raw = String(trimmed.dropFirst(2).dropLast()).uppercased()
        return MarkdownCalloutKind(rawValue: raw)
    }

    private static func parsePipeRow(_ line: String) -> [String]? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, trimmed.contains("|") else { return nil }

        var slice = trimmed[...]
        if slice.first == "|" {
            slice = slice.dropFirst()
        }
        if slice.last == "|", !isEscapedPipe(atEndOf: slice) {
            slice = slice.dropLast()
        }

        var cells: [String] = []
        var current = ""
        var index = slice.startIndex
        while index < slice.endIndex {
            let ch = slice[index]
            if ch == "\\",
               let next = slice.index(index, offsetBy: 1, limitedBy: slice.endIndex),
               next < slice.endIndex,
               slice[next] == "|" {
                current.append("|")
                index = slice.index(after: next)
                continue
            }
            if ch == "|" {
                cells.append(current.trimmingCharacters(in: .whitespaces))
                current.removeAll(keepingCapacity: true)
            } else {
                current.append(ch)
            }
            index = slice.index(after: index)
        }
        cells.append(current.trimmingCharacters(in: .whitespaces))
        return cells.isEmpty ? nil : cells
    }

    private static func isEscapedPipe(atEndOf slice: Substring) -> Bool {
        guard slice.count >= 2 else { return false }
        var backslashes = 0
        var cursor = slice.index(before: slice.endIndex)
        while cursor > slice.startIndex {
            cursor = slice.index(before: cursor)
            if slice[cursor] == "\\" {
                backslashes += 1
            } else {
                break
            }
        }
        return backslashes % 2 == 1
    }

    private static func parseTableDelimiterRow(
        _ line: String,
        expectedColumns: Int
    ) -> [MarkdownTable.ColumnAlignment]? {
        guard expectedColumns > 0, let cells = parsePipeRow(line), cells.count == expectedColumns else {
            return nil
        }
        var alignments: [MarkdownTable.ColumnAlignment] = []
        alignments.reserveCapacity(expectedColumns)
        for cell in cells {
            guard !cell.isEmpty else { return nil }
            let startsColon = cell.hasPrefix(":")
            let endsColon = cell.hasSuffix(":")
            var core = cell[...]
            if startsColon { core = core.dropFirst() }
            if endsColon, !core.isEmpty { core = core.dropLast() }
            guard core.count >= 3, core.allSatisfy({ $0 == "-" }) else {
                return nil
            }
            if startsColon && endsColon {
                alignments.append(.center)
            } else if endsColon {
                alignments.append(.trailing)
            } else {
                alignments.append(.leading)
            }
        }
        return alignments
    }

    private static func backtickRunLength(in chars: [Character], at idx: Int) -> Int {
        var run = 0
        while idx + run < chars.count, chars[idx + run] == "`" {
            run += 1
        }
        return run
    }

    private static func matchInlineDelimiter(in chars: [Character], at idx: Int) -> String? {
        let ch = chars[idx]
        if ch == "*" {
            if idx + 2 < chars.count, chars[idx + 1] == "*", chars[idx + 2] == "*" {
                return "***"
            }
            if idx + 1 < chars.count, chars[idx + 1] == "*" {
                return "**"
            }
            return "*"
        }
        if ch == "~", idx + 1 < chars.count, chars[idx + 1] == "~" {
            return "~~"
        }
        if ch == "_" {
            if idx + 2 < chars.count, chars[idx + 1] == "_", chars[idx + 2] == "_" {
                return "___"
            }
            if idx + 1 < chars.count, chars[idx + 1] == "_" {
                return "__"
            }
            return "_"
        }
        return nil
    }

    private static func isValidInlineOpener(token: String, prevChar: Character?, nextChar: Character?) -> Bool {
        guard let nextChar, !nextChar.isWhitespace else { return false }
        if token == "_" || token == "__" || token == "___" {
            if let prevChar, prevChar.isLetter || prevChar.isNumber {
                return false
            }
        }
        return true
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
