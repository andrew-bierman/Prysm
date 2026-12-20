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

enum MarkdownBlock: Equatable {
    case text(String)
    case codeBlock(language: String?, code: String)
}

enum MarkdownRenderer {
    static func parseBlocks(from content: String) -> [MarkdownBlock] {
        guard !content.isEmpty else { return [] }

        let normalized = content.replacingOccurrences(of: "\r\n", with: "\n")
        let lines = normalized.components(separatedBy: "\n")

        var blocks: [MarkdownBlock] = []
        var textBuffer: [String] = []
        var codeBuffer: [String] = []
        var currentLanguage: String?
        var inCodeBlock = false

        func flushTextBuffer() {
            guard !textBuffer.isEmpty else { return }
            let joined = textBuffer.joined(separator: "\n")
            if !joined.isEmpty {
                blocks.append(.text(joined))
            }
            textBuffer.removeAll()
        }

        func flushCodeBuffer() {
            let joined = codeBuffer.joined(separator: "\n")
            blocks.append(.codeBlock(language: currentLanguage, code: joined))
            codeBuffer.removeAll()
            currentLanguage = nil
        }

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") {
                if inCodeBlock {
                    flushCodeBuffer()
                    inCodeBlock = false
                } else {
                    flushTextBuffer()
                    let lang = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                    currentLanguage = lang.isEmpty ? nil : lang
                    inCodeBlock = true
                }
            } else if inCodeBlock {
                codeBuffer.append(line)
            } else {
                textBuffer.append(line)
            }
        }

        if inCodeBlock {
            flushCodeBuffer()
        } else {
            flushTextBuffer()
        }

        return blocks
    }

    static func parseInlineAttributedString(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .inlineOnlyPreservingWhitespace
        )
        if let attributed = try? AttributedString(markdown: text, options: options) {
            return attributed
        }
        return AttributedString(text)
    }
}

struct MarkdownTextView: View {
    let content: String

    var body: some View {
        let blocks = MarkdownRenderer.parseBlocks(from: content)
        if blocks.isEmpty {
            Text(content)
                .textSelection(.enabled)
        } else {
            VStack(alignment: .leading, spacing: Spacing.small) {
                ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                    switch block {
                    case .text(let text):
                        Text(MarkdownRenderer.parseInlineAttributedString(text))
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)

                    case .codeBlock(let language, let code):
                        VStack(alignment: .leading, spacing: Spacing.xSmall) {
                            if let language, !language.isEmpty {
                                Text(language)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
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
            }
        }
    }
}
