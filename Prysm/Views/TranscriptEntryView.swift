//
//  TranscriptEntryView.swift
//  Prism
//
//  Based on Foundation-Models-Framework-Example
//

import SwiftUI
import FoundationModels

struct TranscriptEntryView: View {
    let entry: Transcript.Entry

    var body: some View {
        switch entry {
        case .prompt(let prompt):
            if let text = extractText(from: prompt.segments), !text.isEmpty {
                MessageBubbleView(message: ChatMessage(content: text, isFromUser: true, timestamp: nil))
            }

        case .response(let response):
            if let text = extractText(from: response.segments), !text.isEmpty {
                MessageBubbleView(message: ChatMessage(entryID: entry.id, content: text, isFromUser: false, timestamp: nil))
            }

        case .instructions:
            EmptyView()

        default:
            EmptyView()
        }
    }

    private func extractText(from segments: [Transcript.Segment]) -> String? {
        let text = segments.compactMap { segment in
            if case .text(let textSegment) = segment {
                return textSegment.content
            }
            return nil
        }.joined(separator: " ")

        return text.isEmpty ? nil : text
    }
}

nonisolated extension MarkdownRenderer {
    static func parseInlineAttributedString(_ text: String, repairStreaming: Bool = false) -> AttributedString {
        if let cached = MarkdownRenderCache.inline(for: text, repairStreaming: repairStreaming) {
            return cached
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
        let links = attributed.runs.filter { $0.link != nil }.map(\.range)
        for range in links {
            attributed[range].swiftUI.underlineStyle = .single
        }
        MarkdownRenderCache.storeInline(attributed, for: text, repairStreaming: repairStreaming)
        return attributed
    }
}

struct MarkdownTextView: View {
    let content: String
    var isStreaming: Bool = false

    /// How far each list level is moved in. Grows with the text.
    @ScaledMetric private var listIndent: CGFloat = 16

    var body: some View {
        let blocks = MarkdownRenderer.parseBlocks(from: content)
        if blocks.isEmpty {
            Text(content)
                .textSelection(.enabled)
        } else {
            VStack(alignment: .leading, spacing: Spacing.small) {
                ForEach(Array(blocks.enumerated()), id: \.offset) { index, block in
                    view(for: block, isLastBlock: index == blocks.count - 1)
                }
            }
        }
    }

    @ViewBuilder
    private func view(for block: MarkdownBlock, isLastBlock: Bool) -> some View {
        let repairInline = isStreaming && isLastBlock
        switch block {
        case .text(let text):
            let segments = MarkdownRenderer.parseTextSegments(from: text)
            if segments.count == 1, case .paragraph(let single) = segments[0] {
                inlineText(single, repairStreaming: repairInline)
            } else {
                VStack(alignment: .leading, spacing: Spacing.small) {
                    ForEach(Array(segments.enumerated()), id: \.offset) { segIndex, segment in
                        segmentView(for: segment, repairStreaming: repairInline && segIndex == segments.count - 1)
                    }
                }
            }

        case .heading(let level, let text):
            inlineText(text, repairStreaming: repairInline)
                .font(headingFont(level))
                .bold()
                .accessibilityAddTraits(.isHeader)

        case .listItem(let level, let marker, let text):
            HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
                Text(marker)
                    .monospacedDigit()
                inlineText(text, repairStreaming: repairInline)
            }
            // Deep lists would otherwise leave no room for text
            .padding(.leading, CGFloat(min(level, 4)) * listIndent)
            .accessibilityElement(children: .combine)

        case .codeBlock(let language, let code):
            MarkdownCodeBlockView(language: language, code: code)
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

private struct MarkdownCodeBlockView: View {
    let language: String?
    let code: String

    @State private var copied = false
    @State private var resetTask: Task<Void, Never>?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var lineCount: Int {
        guard !code.isEmpty else { return 0 }
        return code.utf8.reduce(1) { $0 + ($1 == UInt8(ascii: "\n") ? 1 : 0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xSmall) {
            HStack(spacing: Spacing.small) {
                if let language {
                    Text(language)
                        .font(.caption.monospaced().weight(.medium))
                }
                if lineCount > 1 {
                    Text("\(lineCount) lines")
                        .font(.caption2)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Spacer()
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
                    .foregroundStyle(copied ? Color.accentColor : Color.primary)
                    .messageActionTarget()
                }
                .buttonStyle(.plain)
                .accessibilityHint("Copies the code block to the clipboard")
                .help(copied ? "Copied" : "Copy code")
            }
            ScrollView(.horizontal, showsIndicators: false) {
                Text(code)
                    .font(.system(.callout, design: .monospaced))
                    .textSelection(.enabled)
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
