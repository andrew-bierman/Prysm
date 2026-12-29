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
                    Button {
                        Pasteboard.copy(String(message.content.characters))
                    } label: {
                        Label("Copy", systemImage: "doc.on.doc")
                    }
                }

            if let timestamp = message.timestamp {
                Text(timestamp, style: .relative)
                    .font(.caption2)
                    .foregroundStyle(.secondaryText)
            }

            if !message.isFromUser, let entryID = message.entryID {
                HStack(spacing: 0) {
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
