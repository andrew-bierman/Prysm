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

extension MarkdownRenderer {
    static func parseInlineAttributedString(_ text: String) -> AttributedString {
        if let cached = MarkdownRenderCache.inline(for: text) {
            return cached
        }
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .inlineOnlyPreservingWhitespace
        )
        guard var attributed = try? AttributedString(markdown: text, options: options) else {
            let fallback = AttributedString(text)
            MarkdownRenderCache.storeInline(fallback, for: text)
            return fallback
        }
        // Links have the color of the text around them, so the line is what marks them
        let links = attributed.runs.filter { $0.link != nil }.map(\.range)
        for range in links {
            attributed[range].swiftUI.underlineStyle = .single
        }
        MarkdownRenderCache.storeInline(attributed, for: text)
        return attributed
    }
}

struct MarkdownTextView: View {
    let content: String

    /// How far each list level is moved in. Grows with the text.
    @ScaledMetric private var listIndent: CGFloat = 16

    var body: some View {
        let blocks = MarkdownRenderer.parseBlocks(from: content)
        if blocks.isEmpty {
            Text(content)
                .textSelection(.enabled)
        } else {
            VStack(alignment: .leading, spacing: Spacing.small) {
                ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                    view(for: block)
                }
            }
        }
    }

    @ViewBuilder
    private func view(for block: MarkdownBlock) -> some View {
        switch block {
        case .text(let text):
            inlineText(text)

        case .heading(let level, let text):
            inlineText(text)
                .font(headingFont(level))
                .bold()
                .accessibilityAddTraits(.isHeader)

        case .listItem(let level, let marker, let text):
            HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
                Text(marker)
                    .monospacedDigit()
                inlineText(text)
            }
            // Deep lists would otherwise leave no room for text
            .padding(.leading, CGFloat(min(level, 4)) * listIndent)
            .accessibilityElement(children: .combine)

        case .codeBlock(let language, let code):
            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                HStack {
                    if let language {
                        Text(language)
                            .font(.caption)
                    }
                    Spacer()
                    Button {
                        Pasteboard.copy(code)
                    } label: {
                        Label("Copy Code", systemImage: "doc.on.doc")
                            .labelStyle(.iconOnly)
                            .messageActionTarget()
                    }
                    .buttonStyle(.plain)
                    .help("Copy code")
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(code)
                        .font(.system(.callout, design: .monospaced))
                        .textSelection(.enabled)
                }
            }
            .padding(Spacing.small)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: CornerRadius.small))
        }
    }

    private func inlineText(_ text: String) -> some View {
        Text(MarkdownRenderer.parseInlineAttributedString(text))
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func headingFont(_ level: Int) -> Font {
        switch level {
        case 1: .title2
        case 2: .title3
        default: .headline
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
