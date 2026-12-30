//
//  TranscriptEntryView.swift
//  Prism
//
//  Based on Foundation-Models-Framework-Example
//

import SwiftUI
import FoundationModels

struct TranscriptEntryView: View, Equatable {
    nonisolated struct ExtractedTurn: Equatable, Sendable {
        let entryID: Transcript.Entry.ID
        let text: String
        let isFromUser: Bool
    }

    private let turn: ExtractedTurn?

    init(entry: Transcript.Entry) {
        self.turn = Self.extractTurn(from: entry)
    }

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.turn == rhs.turn
    }

    var body: some View {
        if let turn {
            MessageBubbleView(
                message: ChatMessage(
                    entryID: turn.isFromUser ? nil : turn.entryID,
                    content: turn.text,
                    isFromUser: turn.isFromUser,
                    timestamp: nil
                )
            )
        }
    }

    nonisolated static func extractTurn(from entry: Transcript.Entry) -> ExtractedTurn? {
        switch entry {
        case .prompt(let prompt):
            guard let text = extractText(from: prompt.segments) else { return nil }
            return ExtractedTurn(entryID: entry.id, text: text, isFromUser: true)

        case .response(let response):
            guard let text = extractText(from: response.segments) else { return nil }
            return ExtractedTurn(entryID: entry.id, text: text, isFromUser: false)

        case .instructions:
            return nil

        default:
            return nil
        }
    }

    nonisolated static func extractText(from segments: [Transcript.Segment]) -> String? {
        var single: String?
        var combined: String?
        for segment in segments {
            guard case .text(let textSegment) = segment else { continue }
            if combined != nil {
                combined?.append(" ")
                combined?.append(textSegment.content)
            } else if let first = single {
                var joined = first
                joined.reserveCapacity(first.utf8.count + 1 + textSegment.content.utf8.count)
                joined.append(" ")
                joined.append(textSegment.content)
                combined = joined
            } else {
                single = textSegment.content
            }
        }
        let text = combined ?? single ?? ""
        return text.isEmpty ? nil : text
    }
}

nonisolated extension MarkdownRenderer {
    static func parseInlineAttributedString(_ text: String, repairStreaming: Bool = false) -> AttributedString {
        if let cached = MarkdownRenderCache.inline(for: text, repairStreaming: repairStreaming) {
            return cached
        }
        if !mayContainInlineMarkdown(text) {
            let plain = AttributedString(text)
            MarkdownRenderCache.storeInline(plain, for: text, repairStreaming: repairStreaming)
            return plain
        }
        let source = repairStreaming ? repairStreamingInline(text) : text
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .inlineOnlyPreservingWhitespace
        )
        guard var attributed = try? AttributedString(markdown: source, options: options) else {
            let fallback = AttributedString(text)
            MarkdownRenderCache.storeInline(fallback, for: text, repairStreaming: repairStreaming)
            return fallback
        }
        // Links have the color of the text around them, so the line is what marks them
        var linkRanges: [Range<AttributedString.Index>] = []
        for run in attributed.runs where run[AttributeScopes.FoundationAttributes.LinkAttribute.self] != nil {
            linkRanges.append(run.range)
        }
        for range in linkRanges {
            attributed[range][AttributeScopes.SwiftUIAttributes.UnderlineStyleAttribute.self] = .single
        }
        MarkdownRenderCache.storeInline(attributed, for: text, repairStreaming: repairStreaming)
        return attributed
    }

    /// Sound UTF-8 prefilter that skips cmark inline parsing when a line has no inline syntax,
    /// escapes, entities, autolinks, or CRLF line endings to normalize.
    static func mayContainInlineMarkdown(_ text: String) -> Bool {
        var wRun = 0
        for byte in text.utf8 {
            switch byte {
            case UInt8(ascii: "*"), UInt8(ascii: "_"), UInt8(ascii: "`"),
                 UInt8(ascii: "["), UInt8(ascii: "]"), UInt8(ascii: "~"),
                 UInt8(ascii: "\\"), UInt8(ascii: "<"), UInt8(ascii: "&"),
                 UInt8(ascii: ":"), UInt8(ascii: "@"), UInt8(ascii: "\r"):
                return true
            case UInt8(ascii: "w"), UInt8(ascii: "W"):
                wRun += 1
            case UInt8(ascii: "."):
                if wRun >= 3 { return true }
                wRun = 0
            default:
                wRun = 0
            }
        }
        return false
    }

    /// Counts lines in a code block in a single UTF-8 pass without splitting into substrings.
    static func codeLineCount(in code: String) -> Int {
        guard !code.isEmpty else { return 0 }
        var count = 1
        for byte in code.utf8 where byte == UInt8(ascii: "\n") {
            count += 1
        }
        return count
    }
}

struct MarkdownTextView: View, Equatable {
    let content: String
    var isStreaming: Bool = false

    /// How far each list level is moved in. Grows with the text.
    @ScaledMetric private var listIndent: CGFloat = 16

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.content == rhs.content && lhs.isStreaming == rhs.isStreaming
    }

    var body: some View {
        let blocks = MarkdownRenderer.parseBlocks(from: content)
        if blocks.isEmpty {
            Text(content)
                .textSelection(.enabled)
        } else {
            VStack(alignment: .leading, spacing: Spacing.small) {
                ForEach(Array(blocks.enumerated()), id: \.offset) { index, block in
                    MarkdownBlockRow(
                        block: block,
                        repairStreaming: isStreaming && index == blocks.count - 1,
                        listIndent: listIndent
                    )
                    .equatable()
                }
            }
        }
    }
}

private struct MarkdownBlockRow: View, Equatable {
    let block: MarkdownBlock
    let repairStreaming: Bool
    let listIndent: CGFloat

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.block == rhs.block
            && lhs.repairStreaming == rhs.repairStreaming
            && lhs.listIndent == rhs.listIndent
    }

    var body: some View {
        switch block {
        case .text(let text):
            let segments = MarkdownRenderer.parseTextSegments(from: text)
            if segments.count == 1, case .paragraph(let single) = segments[0] {
                inlineText(single, repairStreaming: repairStreaming)
            } else {
                VStack(alignment: .leading, spacing: Spacing.small) {
                    ForEach(Array(segments.enumerated()), id: \.offset) { segIndex, segment in
                        segmentView(for: segment, repairStreaming: repairStreaming && segIndex == segments.count - 1)
                    }
                }
            }

        case .heading(let level, let text):
            inlineText(text, repairStreaming: repairStreaming)
                .font(headingFont(level))
                .bold()
                .accessibilityAddTraits(.isHeader)

        case .listItem(let level, let marker, let text):
            HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
                Text(marker)
                    .monospacedDigit()
                inlineText(text, repairStreaming: repairStreaming)
            }
            // Deep lists would otherwise leave no room for text
            .padding(.leading, CGFloat(min(level, 4)) * listIndent)
            .accessibilityElement(children: .combine)

        case .codeBlock(let language, let code):
            MarkdownCodeBlockView(language: language, code: code)
                .equatable()
        }
    }

    @ViewBuilder
    private func segmentView(for segment: MarkdownTextSegment, repairStreaming: Bool) -> some View {
        switch segment {
        case .paragraph(let text):
            inlineText(text, repairStreaming: repairStreaming)

        case .blockquote(let kind, let text):
            let accent = calloutColor(for: kind)
            HStack(alignment: .top, spacing: Spacing.small) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(accent)
                    .frame(width: 3)
                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    if let kind {
                        HStack(spacing: Spacing.xSmall) {
                            Image(systemName: kind.systemImage)
                                .accessibilityHidden(true)
                            Text(kind.title)
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(accent)
                        .accessibilityElement(children: .combine)
                    }
                    if !text.isEmpty {
                        inlineText(text, repairStreaming: repairStreaming)
                            .foregroundStyle(kind == nil ? .secondary : .primary)
                    }
                }
                .padding(.vertical, 2)
            }
            .padding(.horizontal, Spacing.small)
            .padding(.vertical, Spacing.xSmall)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(accent.opacity(0.08), in: RoundedRectangle(cornerRadius: CornerRadius.small, style: .continuous))

        case .table(let table):
            ScrollView(.horizontal, showsIndicators: false) {
                Grid(alignment: .leading, horizontalSpacing: Spacing.medium, verticalSpacing: Spacing.xSmall) {
                    GridRow {
                        ForEach(Array(table.headers.enumerated()), id: \.offset) { col, header in
                            inlineText(header, repairStreaming: false)
                                .font(.subheadline.weight(.semibold))
                                .gridColumnAlignment(horizontalAlignment(for: table.alignments[col]))
                        }
                    }
                    Divider()
                    ForEach(Array(table.rows.enumerated()), id: \.offset) { rowIndex, row in
                        GridRow {
                            ForEach(Array(row.enumerated()), id: \.offset) { col, cell in
                                inlineText(
                                    cell,
                                    repairStreaming: repairStreaming
                                        && rowIndex == table.rows.count - 1
                                        && col == row.count - 1
                                )
                                .font(.subheadline)
                            }
                        }
                    }
                }
                .padding(Spacing.small)
            }
            .prysmGlassSurface(cornerRadius: CornerRadius.small)
            .overlay(
                RoundedRectangle(cornerRadius: CornerRadius.small, style: .continuous)
                    .strokeBorder(.separator.opacity(0.35), lineWidth: 1)
            )
        }
    }

    private func inlineText(_ text: String, repairStreaming: Bool) -> some View {
        Text(MarkdownRenderer.parseInlineAttributedString(text, repairStreaming: repairStreaming))
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func horizontalAlignment(for alignment: MarkdownTable.ColumnAlignment) -> HorizontalAlignment {
        switch alignment {
        case .leading: .leading
        case .center: .center
        case .trailing: .trailing
        }
    }

    private func calloutColor(for kind: MarkdownCalloutKind?) -> Color {
        switch kind {
        case .note: .blue
        case .tip: .green
        case .important: .purple
        case .warning: .orange
        case .caution: .red
        case nil: .secondary
        }
    }

    private func headingFont(_ level: Int) -> Font {
        switch level {
        case 1: .title2
        case 2: .title3
        default: .headline
        }
    }
}

private struct MarkdownCodeBlockView: View, Equatable {
    let language: String?
    let code: String
    private let lineCount: Int

    @State private var copied = false
    @State private var wrapsLines = false
    @State private var resetTask: Task<Void, Never>?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    init(language: String?, code: String) {
        let trimmed = language?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.language = (trimmed?.isEmpty == false) ? trimmed : nil
        self.code = code
        self.lineCount = MarkdownRenderer.codeLineCount(in: code)
    }

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.language == rhs.language && lhs.code == rhs.code
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xSmall) {
            HStack(spacing: Spacing.small) {
                if let language {
                    Text(language)
                        .font(.caption.monospaced().weight(.semibold))
                        .padding(.horizontal, Spacing.small)
                        .padding(.vertical, 2)
                        .background(.quaternary.opacity(0.6), in: Capsule())
                }
                if lineCount > 1 {
                    Text("\(lineCount) lines")
                        .font(.caption2)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.15)) {
                        wrapsLines.toggle()
                    }
                } label: {
                    Label(
                        wrapsLines ? "Scroll Lines" : "Wrap Lines",
                        systemImage: wrapsLines ? "arrow.left.and.right" : "text.alignleft"
                    )
                    .labelStyle(.iconOnly)
                    .foregroundStyle(wrapsLines ? Color.accentColor : Color.secondary)
                    .messageActionTarget()
                }
                .buttonStyle(.plain)
                .sensoryFeedback(.selection, trigger: wrapsLines)
                .accessibilityHint("Toggles line wrapping for the code block")
                .help(wrapsLines ? "Scroll horizontally" : "Wrap lines")

                Button {
                    Pasteboard.copy(code)
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.15)) {
                        copied = true
                    }
                    resetTask?.cancel()
                    resetTask = Task {
                        try? await Task.sleep(for: .seconds(1.5))
                        guard !Task.isCancelled else { return }
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.15)) {
                            copied = false
                        }
                        resetTask = nil
                    }
                } label: {
                    Label(
                        copied ? "Copied" : "Copy Code",
                        systemImage: copied ? "checkmark" : "doc.on.doc"
                    )
                    .labelStyle(.iconOnly)
                    .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                    .foregroundStyle(copied ? Color.accentColor : Color.primary)
                    .messageActionTarget()
                }
                .buttonStyle(.plain)
                .sensoryFeedback(.success, trigger: copied)
                .accessibilityHint("Copies the code block to the clipboard")
                .help(copied ? "Copied" : "Copy code")
            }
            let highlightedCode = CodeSyntaxHighlighter.highlight(
                code,
                fenceInfo: language,
                colorScheme: colorScheme
            )
            if wrapsLines {
                Text(highlightedCode)
                    .font(.system(.callout, design: .monospaced))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(highlightedCode)
                        .font(.system(.callout, design: .monospaced))
                        .textSelection(.enabled)
                }
            }
        }
        .padding(Spacing.small)
        .frame(maxWidth: .infinity, alignment: .leading)
        .prysmGlassSurface(cornerRadius: CornerRadius.small)
        .overlay(
            RoundedRectangle(cornerRadius: CornerRadius.small, style: .continuous)
                .strokeBorder(.separator.opacity(0.35), lineWidth: 1)
        )
        .onDisappear {
            resetTask?.cancel()
            resetTask = nil
            if copied {
                copied = false
            }
        }
    }
}

extension View {
    /// Gives a small symbol inside a message a target that is easy to hit.
    func messageActionTarget() -> some View {
#if os(macOS)
        let size: CGFloat = 28
#else
        let size: CGFloat = 44
#endif
        return frame(minWidth: size, minHeight: size)
            .contentShape(Rectangle())
    }
}
