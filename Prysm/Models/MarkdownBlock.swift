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

private nonisolated func trimmingHorizontalWhitespace(_ slice: Substring) -> Substring {
    var start = slice.startIndex
    var end = slice.endIndex
    while start < end {
        let ch = slice[start]
        if ch == " " || ch == "\t" || (ch.isWhitespace && !ch.isNewline) {
            start = slice.index(after: start)
        } else {
            break
        }
    }
    while end > start {
        let prev = slice.index(before: end)
        let ch = slice[prev]
        if ch == " " || ch == "\t" || (ch.isWhitespace && !ch.isNewline) {
            end = prev
        } else {
            break
        }
    }
    return slice[start..<end]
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
        self.init(openingSlice: line[...])
    }

    /// Zero-copy slice initializer avoiding per-line String allocation during Markdown parsing.
    init?(openingSlice line: Substring) {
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
        if char == "`", tail.utf8.contains(UInt8(ascii: "`")) {
            return nil
        }

        indentation = String(leadingWS) + String(repeating: " ", count: listPrefixCount)
        marker = fenceRun
        fenceChar = char
        let info = trimmingHorizontalWhitespace(tail)
        language = info.isEmpty ? nil : String(info)
    }

    /// Code can hold shorter fences, and fences that name a language.
    func isClosed(by line: String) -> Bool {
        isClosed(bySlice: line[...])
    }

    func isClosed(bySlice line: Substring) -> Bool {
        let trimmed = trimmingHorizontalWhitespace(line)
        return trimmed.count >= marker.count && trimmed.allSatisfy { $0 == fenceChar }
    }

    /// The line without the indentation that it shares with the fence.
    func code(in line: String) -> String {
        String(code(inSlice: line[...]))
    }

    func code(inSlice line: Substring) -> Substring {
        guard !indentation.isEmpty else { return line }
        let shared = line.prefix(indentation.count).prefix { $0 == " " || $0 == "\t" }
        return line.dropFirst(shared.count)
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
        let lines = splitLineSlices(content)

        var blocks: [MarkdownBlock] = []
        var textLines: [Substring] = []
        var codeLines: [Substring] = []
        var openFence: CodeFence?
        /// Indentation of each list that the current line may belong to.
        var listIndents: [Int] = []

        func endText() {
            guard !textLines.isEmpty else { return }
            let isBlank: (Substring) -> Bool = { line in line.allSatisfy(\.isWhitespace) }
            if textLines.count == 1 {
                if !isBlank(textLines[0]) {
                    blocks.append(.text(String(textLines[0])))
                }
                textLines.removeAll(keepingCapacity: true)
                return
            }
            // The layout puts space between blocks, so blank lines there would double it
            let text = textLines.drop(while: isBlank).reversed().drop(while: isBlank).reversed()
            if !text.isEmpty {
                blocks.append(.text(text.joined(separator: "\n")))
            }
            textLines.removeAll(keepingCapacity: true)
        }

        func endCode() {
            guard let fence = openFence else { return }
            blocks.append(.codeBlock(language: fence.language, code: codeLines.joined(separator: "\n")))
            codeLines.removeAll(keepingCapacity: true)
            openFence = nil
        }

        func addListItem(marker: String, text: String, in line: Substring) {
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
            if let fence = openFence {
                if fence.isClosed(bySlice: line) {
                    endCode()
                } else {
                    codeLines.append(fence.code(inSlice: line))
                }
                continue
            }

            let trimmed = trimmingHorizontalWhitespace(line)
            let firstByte = trimmed.utf8.first
            let mayStartFence = trimmed.utf8.count >= 3 && (
                firstByte == UInt8(ascii: "`") ||
                firstByte == UInt8(ascii: "~") ||
                firstByte == UInt8(ascii: "-") ||
                firstByte == UInt8(ascii: "*") ||
                firstByte == UInt8(ascii: "+") ||
                (firstByte.map { $0 >= UInt8(ascii: "0") && $0 <= UInt8(ascii: "9") } ?? false)
            ) && (trimmed.utf8.contains(UInt8(ascii: "`")) || trimmed.utf8.contains(UInt8(ascii: "~")))

            if mayStartFence, let fence = CodeFence(openingSlice: line) {
                endText()
                if let (marker, _) = listItem(in: trimmed) {
                    addListItem(marker: marker, text: "", in: line)
                }
                openFence = fence
            } else if firstByte == UInt8(ascii: "#"), let (level, text) = heading(in: trimmed) {
                endText()
                listIndents.removeAll(keepingCapacity: true)
                blocks.append(.heading(level: level, text: text))
            } else if let firstByte,
                      firstByte == UInt8(ascii: "-") ||
                      firstByte == UInt8(ascii: "*") ||
                      firstByte == UInt8(ascii: "+") ||
                      (firstByte >= UInt8(ascii: "0") && firstByte <= UInt8(ascii: "9")),
                      let (marker, text) = listItem(in: trimmed) {
                endText()
                addListItem(marker: marker, text: text, in: line)
            } else if !trimmed.isEmpty, indentation(of: line) >= 2, textLines.isEmpty,
                      case .listItem(let level, let marker, let text) = blocks.last {
                // An indented line goes on with the item above it
                blocks[blocks.count - 1] = .listItem(level: level, marker: marker, text: text + "\n" + trimmed)
            } else {
                if !trimmed.isEmpty {
                    listIndents.removeAll(keepingCapacity: true)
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

        let lines = splitLineSlices(text)
        var segments: [MarkdownTextSegment] = []
        var paragraphBuffer: [Substring] = []

        func flushParagraph() {
            guard !paragraphBuffer.isEmpty else { return }
            let isBlank: (Substring) -> Bool = { line in line.allSatisfy(\.isWhitespace) }
            let trimmed = paragraphBuffer.drop(while: isBlank).reversed().drop(while: isBlank).reversed()
            if !trimmed.isEmpty {
                segments.append(.paragraph(trimmed.joined(separator: "\n")))
            }
            paragraphBuffer.removeAll(keepingCapacity: true)
        }

        var index = 0
        while index < lines.count {
            let line = lines[index]
            let trimmedLeading = line.drop { $0 == " " || $0 == "\t" }

            if hasQuote, trimmedLeading.utf8.first == UInt8(ascii: ">") {
                flushParagraph()
                var quoteLines: [Substring] = []
                while index < lines.count {
                    let candidate = lines[index].drop { $0 == " " || $0 == "\t" }
                    guard candidate.utf8.first == UInt8(ascii: ">") else { break }
                    var stripped = candidate.dropFirst()
                    if stripped.utf8.first == UInt8(ascii: " ") {
                        stripped = stripped.dropFirst()
                    }
                    quoteLines.append(stripped)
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
               line.utf8.contains(UInt8(ascii: "|")),
               lines[index + 1].utf8.contains(UInt8(ascii: "-")),
               let headers = parsePipeRow(line),
               let alignments = parseTableDelimiterRow(lines[index + 1], expectedColumns: headers.count) {
                flushParagraph()
                index += 2
                var rows: [[String]] = []
                while index < lines.count {
                    let candidateTrimmed = lines[index].drop { $0 == " " || $0 == "\t" }
                    if candidateTrimmed.utf8.first == UInt8(ascii: ">") { break }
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
        let lastLineSlice = hasTrailingCR ? rawLastLine.dropLast() : rawLastLine
        guard !lastLineSlice.isEmpty else { return text }

        // Fast path: plain streaming text without any inline opener byte cannot have an unclosed delimiter.
        var hasDelimiterTrigger = false
        var isPureSingleByteASCII = true
        for byte in lastLineSlice.utf8 {
            if byte >= 0x80 || byte == 0x0D {
                isPureSingleByteASCII = false
            }
            if byte == UInt8(ascii: "`") ||
               byte == UInt8(ascii: "*") ||
               byte == UInt8(ascii: "_") ||
               byte == UInt8(ascii: "~") ||
               byte == UInt8(ascii: "[") {
                hasDelimiterTrigger = true
            }
        }
        guard hasDelimiterTrigger else { return text }

        if isPureSingleByteASCII,
           let suffix = lastLineSlice.utf8.withContiguousStorageIfAvailable({ repairStreamingInlineASCIISuffix($0) }) {
            guard !suffix.isEmpty else { return text }
            if hasTrailingCR {
                return String(text.dropLast()) + suffix + "\r"
            }
            return text + suffix
        }

        return repairStreamingInlineCharacters(text, lastLineSlice: lastLineSlice, hasTrailingCR: hasTrailingCR)
    }

    static func repairStreamingInlineCharacterFallback(_ text: String) -> String {
        guard !text.isEmpty else { return text }
        let scalars = text.unicodeScalars
        let lastNewline = scalars.lastIndex(of: "\n")
        let lastLineStart = lastNewline.map { scalars.index(after: $0) } ?? text.startIndex
        let rawLastLine = text[lastLineStart...]
        let hasTrailingCR = rawLastLine.utf8.last == UInt8(ascii: "\r")
        let lastLineSlice = hasTrailingCR ? rawLastLine.dropLast() : rawLastLine
        guard !lastLineSlice.isEmpty else { return text }
        return repairStreamingInlineCharacters(text, lastLineSlice: lastLineSlice, hasTrailingCR: hasTrailingCR)
    }

    private static func repairStreamingInlineCharacters(
        _ text: String,
        lastLineSlice: Substring,
        hasTrailingCR: Bool
    ) -> String {
        let chars = Array(lastLineSlice)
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

    /// Splits LF and CRLF lines in one pass as zero-copy Substring slices without allocating per-line Strings.
    private static func splitLineSlices(_ content: String) -> [Substring] {
        let scalars = content.unicodeScalars
        var lines: [Substring] = []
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
                lines.append(content[lineStart..<lineEnd])
                lineStart = scalars.index(after: cursor)
            }
            cursor = scalars.index(after: cursor)
        }
        lines.append(content[lineStart..<scalars.endIndex])
        return lines
    }

    private static func parseCalloutHeader(_ firstLine: Substring) -> MarkdownCalloutKind? {
        let trimmed = trimmingHorizontalWhitespace(firstLine)
        guard trimmed.utf8.count >= 6, trimmed.hasPrefix("[!"), trimmed.hasSuffix("]") else { return nil }
        let inner = trimmed.dropFirst(2).dropLast()
        let utf8 = inner.utf8
        for byte in utf8 where byte >= 0x80 {
            return MarkdownCalloutKind(rawValue: String(inner).uppercased())
        }
        switch utf8.count {
        case 3:
            return asciiEqualsLower(utf8, "tip") ? .tip : nil
        case 4:
            return asciiEqualsLower(utf8, "note") ? .note : nil
        case 7:
            if asciiEqualsLower(utf8, "warning") { return .warning }
            if asciiEqualsLower(utf8, "caution") { return .caution }
            return nil
        case 9:
            return asciiEqualsLower(utf8, "important") ? .important : nil
        default:
            return nil
        }
    }

    private static func asciiEqualsLower(_ slice: Substring.UTF8View, _ lowerLiteral: StaticString) -> Bool {
        var idx = slice.startIndex
        var offset = 0
        let ptr = lowerLiteral.utf8Start
        let len = lowerLiteral.utf8CodeUnitCount
        while idx < slice.endIndex && offset < len {
            let b = slice[idx]
            let lower = (b >= UInt8(ascii: "A") && b <= UInt8(ascii: "Z")) ? (b | 0x20) : b
            if lower != ptr[offset] { return false }
            idx = slice.index(after: idx)
            offset += 1
        }
        return idx == slice.endIndex && offset == len
    }

    private static func parsePipeRow(_ line: Substring) -> [String]? {
        let trimmed = trimmingHorizontalWhitespace(line)
        guard !trimmed.isEmpty, trimmed.utf8.contains(UInt8(ascii: "|")) else { return nil }

        var slice = trimmed
        if slice.first == "|" {
            slice = slice.dropFirst()
        }
        if slice.last == "|", !isEscapedPipe(atEndOf: slice) {
            slice = slice.dropLast()
        }

        if !slice.utf8.contains(UInt8(ascii: "\\")) {
            var cells: [String] = []
            let utf8 = slice.utf8
            var cellStart = utf8.startIndex
            var cursor = cellStart
            while cursor < utf8.endIndex {
                if utf8[cursor] == UInt8(ascii: "|") {
                    cells.append(String(trimmingHorizontalWhitespace(slice[cellStart..<cursor])))
                    cursor = utf8.index(after: cursor)
                    cellStart = cursor
                } else {
                    cursor = utf8.index(after: cursor)
                }
            }
            cells.append(String(trimmingHorizontalWhitespace(slice[cellStart..<utf8.endIndex])))
            return cells.isEmpty ? nil : cells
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
                cells.append(String(trimmingHorizontalWhitespace(current[...])))
                current.removeAll(keepingCapacity: true)
            } else {
                current.append(ch)
            }
            index = slice.index(after: index)
        }
        cells.append(String(trimmingHorizontalWhitespace(current[...])))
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
        _ line: Substring,
        expectedColumns: Int
    ) -> [MarkdownTable.ColumnAlignment]? {
        guard expectedColumns > 0 else { return nil }
        if !line.utf8.contains(UInt8(ascii: "\\")) {
            let trimmed = trimmingHorizontalWhitespace(line)
            guard !trimmed.isEmpty, trimmed.utf8.contains(UInt8(ascii: "|")) else { return nil }
            var slice = trimmed
            if slice.utf8.first == UInt8(ascii: "|") { slice = slice.dropFirst() }
            if slice.utf8.last == UInt8(ascii: "|") { slice = slice.dropLast() }

            var alignments: [MarkdownTable.ColumnAlignment] = []
            alignments.reserveCapacity(expectedColumns)
            let utf8 = slice.utf8
            var cellStart = utf8.startIndex
            var cursor = cellStart
            while true {
                let isEnd = cursor == utf8.endIndex
                if isEnd || utf8[cursor] == UInt8(ascii: "|") {
                    if alignments.count >= expectedColumns { return nil }
                    let cell = trimmingHorizontalWhitespace(slice[cellStart..<cursor])
                    guard let alignment = parseDelimiterCellAlignment(cell) else { return nil }
                    alignments.append(alignment)
                    if isEnd { break }
                    cursor = utf8.index(after: cursor)
                    cellStart = cursor
                } else {
                    cursor = utf8.index(after: cursor)
                }
            }
            return alignments.count == expectedColumns ? alignments : nil
        }

        guard let cells = parsePipeRow(line), cells.count == expectedColumns else {
            return nil
        }
        var alignments: [MarkdownTable.ColumnAlignment] = []
        alignments.reserveCapacity(expectedColumns)
        for cell in cells {
            guard let alignment = parseDelimiterCellAlignment(cell[...]) else { return nil }
            alignments.append(alignment)
        }
        return alignments
    }

    private static func parseDelimiterCellAlignment(_ cell: Substring) -> MarkdownTable.ColumnAlignment? {
        guard !cell.isEmpty else { return nil }
        let startsColon = cell.utf8.first == UInt8(ascii: ":")
        let endsColon = cell.utf8.last == UInt8(ascii: ":")
        var core = cell
        if startsColon { core = core.dropFirst() }
        if endsColon, !core.isEmpty { core = core.dropLast() }
        guard core.utf8.count >= 3, core.utf8.allSatisfy({ $0 == UInt8(ascii: "-") }) else {
            return nil
        }
        if startsColon && endsColon {
            return .center
        } else if endsColon {
            return .trailing
        } else {
            return .leading
        }
    }

    private nonisolated enum InlineASCIIDelimiter: Equatable, Sendable {
        case star1, star2, star3
        case tilde2
        case under1, under2, under3

        var length: Int {
            switch self {
            case .star1, .under1: 1
            case .star2, .tilde2, .under2: 2
            case .star3, .under3: 3
            }
        }

        var isUnderscore: Bool {
            switch self {
            case .under1, .under2, .under3: true
            default: false
            }
        }

        var literal: String {
            switch self {
            case .star1: "*"
            case .star2: "**"
            case .star3: "***"
            case .tilde2: "~~"
            case .under1: "_"
            case .under2: "__"
            case .under3: "___"
            }
        }

        func hasPrefix(_ shorter: InlineASCIIDelimiter) -> Bool {
            switch (self, shorter) {
            case (.star2, .star1), (.star3, .star1), (.star3, .star2),
                 (.under2, .under1), (.under3, .under1), (.under3, .under2):
                true
            default:
                false
            }
        }
    }

    private static func isASCIIWhitespaceByte(_ byte: UInt8) -> Bool {
        byte == 0x20 || (byte >= 0x09 && byte <= 0x0D)
    }

    private static func isASCIILetterOrNumberByte(_ byte: UInt8) -> Bool {
        (byte >= UInt8(ascii: "A") && byte <= UInt8(ascii: "Z")) ||
        (byte >= UInt8(ascii: "a") && byte <= UInt8(ascii: "z")) ||
        (byte >= UInt8(ascii: "0") && byte <= UInt8(ascii: "9"))
    }

    private static func backtickRunLengthASCII(in bytes: UnsafeBufferPointer<UInt8>, at idx: Int) -> Int {
        var run = 0
        while idx + run < bytes.count, bytes[idx + run] == UInt8(ascii: "`") {
            run += 1
        }
        return run
    }

    private static func matchInlineDelimiterASCII(
        in bytes: UnsafeBufferPointer<UInt8>,
        at idx: Int
    ) -> InlineASCIIDelimiter? {
        let b = bytes[idx]
        if b == UInt8(ascii: "*") {
            if idx + 2 < bytes.count, bytes[idx + 1] == UInt8(ascii: "*"), bytes[idx + 2] == UInt8(ascii: "*") {
                return .star3
            }
            if idx + 1 < bytes.count, bytes[idx + 1] == UInt8(ascii: "*") {
                return .star2
            }
            return .star1
        }
        if b == UInt8(ascii: "~"), idx + 1 < bytes.count, bytes[idx + 1] == UInt8(ascii: "~") {
            return .tilde2
        }
        if b == UInt8(ascii: "_") {
            if idx + 2 < bytes.count, bytes[idx + 1] == UInt8(ascii: "_"), bytes[idx + 2] == UInt8(ascii: "_") {
                return .under3
            }
            if idx + 1 < bytes.count, bytes[idx + 1] == UInt8(ascii: "_") {
                return .under2
            }
            return .under1
        }
        return nil
    }

    /// Zero-`Array<Character>` ASCII streaming delimiter scanner returning only the needed closing suffix.
    private static func repairStreamingInlineASCIISuffix(_ bytes: UnsafeBufferPointer<UInt8>) -> String {
        var openCodeBackticks: Int?
        var stack: [(token: InlineASCIIDelimiter, hasNonWhitespaceContent: Bool)] = []
        var openLinkParenDepth = 0
        var sawBracketOpen = false

        var idx = 0
        let count = bytes.count
        while idx < count {
            let b = bytes[idx]

            if let openRun = openCodeBackticks {
                if b == UInt8(ascii: "`") {
                    let run = backtickRunLengthASCII(in: bytes, at: idx)
                    if run == openRun {
                        openCodeBackticks = nil
                    }
                    idx += run
                } else {
                    idx += 1
                }
                continue
            }

            if b == UInt8(ascii: "\\") {
                if let last = stack.indices.last {
                    stack[last].hasNonWhitespaceContent = true
                }
                idx += 2
                continue
            }

            if b == UInt8(ascii: "`") {
                let run = backtickRunLengthASCII(in: bytes, at: idx)
                openCodeBackticks = run
                if let last = stack.indices.last {
                    stack[last].hasNonWhitespaceContent = true
                }
                idx += run
                continue
            }

            if b == UInt8(ascii: "[") {
                sawBracketOpen = true
            } else if b == UInt8(ascii: "]") {
                if sawBracketOpen, idx + 1 < count, bytes[idx + 1] == UInt8(ascii: "(") {
                    openLinkParenDepth += 1
                    sawBracketOpen = false
                    idx += 2
                    continue
                }
                sawBracketOpen = false
            } else if b == UInt8(ascii: "("), openLinkParenDepth > 0 {
                openLinkParenDepth += 1
            } else if b == UInt8(ascii: ")"), openLinkParenDepth > 0 {
                openLinkParenDepth -= 1
            }

            if openLinkParenDepth == 0, let token = matchInlineDelimiterASCII(in: bytes, at: idx) {
                let prevByte: UInt8? = idx > 0 ? bytes[idx - 1] : nil
                let nextIdx = idx + token.length
                let nextByte: UInt8? = nextIdx < count ? bytes[nextIdx] : nil

                if let matchIdx = stack.lastIndex(where: { $0.token == token }) {
                    stack.removeSubrange(matchIdx...)
                } else if let last = stack.last, token.length > last.token.length, token.hasPrefix(last.token) {
                    stack.removeLast()
                    idx += last.token.length
                    continue
                } else if let nextByte,
                          !isASCIIWhitespaceByte(nextByte),
                          !(token.isUnderscore && (prevByte.map(isASCIILetterOrNumberByte) ?? false)) {
                    stack.append((token: token, hasNonWhitespaceContent: false))
                } else if let last = stack.indices.last {
                    stack[last].hasNonWhitespaceContent = true
                }
                idx += token.length
                continue
            }

            if !isASCIIWhitespaceByte(b) {
                for sIdx in stack.indices {
                    stack[sIdx].hasNonWhitespaceContent = true
                }
            }
            idx += 1
        }

        var suffix = ""
        if let openRun = openCodeBackticks {
            if count > 0, bytes[count - 1] == UInt8(ascii: "`") {
                suffix += " "
            }
            suffix += String(repeating: "`", count: openRun)
        }
        if openLinkParenDepth > 0 {
            suffix += String(repeating: ")", count: openLinkParenDepth)
        }
        for item in stack.reversed() where item.hasNonWhitespaceContent {
            suffix += item.token.literal
        }
        return suffix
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

    private static func heading(in line: Substring) -> (level: Int, text: String)? {
        let level = line.prefix { $0 == "#" }.count
        guard (1...6).contains(level) else { return nil }
        let rest = line.dropFirst(level)
        guard rest.first?.isWhitespace == true else { return nil }
        let text = trimmingHorizontalWhitespace(rest)
        return text.isEmpty ? nil : (level, String(text))
    }

    private static func listItem(in line: Substring) -> (marker: String, text: String)? {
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
        let text = trimmingHorizontalWhitespace(rest)
        // Lines such as "- - -" are dividers
        guard text.contains(where: { !"-*+ ".contains($0) }) else { return nil }
        return (marker, String(text))
    }

    private static func indentation(of line: Substring) -> Int {
        line.prefix { $0 == " " || $0 == "\t" }.reduce(0) { $0 + ($1 == "\t" ? 4 : 1) }
    }
}
