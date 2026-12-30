//
//  MessageBubbleView.swift
//  Prism
//
//  Based on Foundation-Models-Framework-Example
//

import SwiftUI
import FoundationModels

struct MessageBubbleView: View {
    let message: ChatMessage
    var isStreaming: Bool = false
    @Environment(ChatViewModel.self) var viewModel
    @AppStorage("accentColor") private var accentColorName = "blue"
    @State private var hasCopied = false

    var body: some View {
        HStack {
            if message.isFromUser {
                Spacer(minLength: 60)
                messageContent
            } else {
                messageContent
                Spacer(minLength: 60)
            }
        }
        .frame(maxWidth: .infinity, alignment: message.isFromUser ? .trailing : .leading)
        .padding(.horizontal)
        // Names the speaker while the text and buttons inside stay reachable
        .accessibilityElement(children: .contain)
        .accessibilityLabel(message.isFromUser ? "You said" : "Prysm said")
    }

    private var messageContent: some View {
        VStack(alignment: message.isFromUser ? .trailing : .leading, spacing: Spacing.xSmall) {
            bubble
                .padding(.horizontal, Spacing.medium)
                .padding(.vertical, Spacing.small)
                .background(
                    message.isFromUser
                        ? AppAppearanceSettings.bubbleColor(for: accentColorName)
                        : Color.gray.opacity(0.2)
                )
                .clipShape(RoundedRectangle(cornerRadius: CornerRadius.large))
                .contextMenu {
                    Button("Copy", systemImage: "doc.on.doc", action: copyText)
                    if canRegenerate {
                        Button("Regenerate", systemImage: "arrow.clockwise", action: regenerate)
                    }
                }

            if let timestamp = message.timestamp {
                Text(timestamp, style: .relative)
                    .font(.caption2)
                    .foregroundStyle(.secondaryText)
            }

            if !message.isFromUser, let entryID = message.entryID {
                HStack(spacing: 0) {
                    copyButton
                    if canRegenerate {
                        regenerateButton
                    }
                    ratingButton(.positive, for: entryID)
                    ratingButton(.negative, for: entryID)
                }
            }
        }
        .frame(maxWidth: 680, alignment: message.isFromUser ? .trailing : .leading)
    }

    @ViewBuilder
    private var bubble: some View {
        // The accent color of links is too close to either bubble color to read
        let text = MarkdownTextView(content: String(message.content.characters), isStreaming: isStreaming)
        if message.isFromUser {
            text
                .foregroundStyle(AppAppearanceSettings.bubbleTextColor)
                .tint(AppAppearanceSettings.bubbleTextColor)
        } else {
            text
                .tint(Color.primary)
        }
    }

    private var canRegenerate: Bool {
        guard let entryID = message.entryID else { return false }
        return entryID == viewModel.regenerableResponseID
    }

    private func copyText() {
        Pasteboard.copy(String(message.content.characters))
    }

    private func regenerate() {
        Task { await viewModel.regenerateLastAnswer() }
    }

    private var copyButton: some View {
        Button {
            copyText()
            hasCopied = true
        } label: {
            Image(systemName: hasCopied ? "checkmark" : "doc.on.doc")
                .font(.footnote)
                .messageActionTarget()
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .accessibilityLabel(hasCopied ? "Copied" : "Copy")
        .help(hasCopied ? "Copied" : "Copy")
        .task(id: hasCopied) {
            guard hasCopied else { return }
            try? await Task.sleep(for: .seconds(1.5))
            hasCopied = false
        }
    }

    private var regenerateButton: some View {
        Button(action: regenerate) {
            Image(systemName: "arrow.clockwise")
                .font(.footnote)
                .messageActionTarget()
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .accessibilityLabel("Regenerate answer")
        .help("Regenerate answer")
    }

    private func ratingButton(
        _ sentiment: LanguageModelFeedback.Sentiment,
        for entryID: Transcript.Entry.ID
    ) -> some View {
        let isSelected = viewModel.getFeedback(for: entryID) == sentiment
        let isPositive = sentiment == .positive
        let symbol = isPositive ? "hand.thumbsup" : "hand.thumbsdown"
        let label = switch (isPositive, isSelected) {
        case (true, false): "Mark as helpful"
        case (true, true): "Marked as helpful"
        case (false, false): "Mark as not helpful"
        case (false, true): "Marked as not helpful"
        }
        return Button {
            guard !isSelected else { return }
            viewModel.submitFeedback(for: entryID, sentiment: sentiment)
        } label: {
            Image(systemName: isSelected ? "\(symbol).fill" : symbol)
                .font(.footnote)
                .messageActionTarget()
        }
        .buttonStyle(.plain)
        .foregroundStyle(isSelected ? .primary : .secondary)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
