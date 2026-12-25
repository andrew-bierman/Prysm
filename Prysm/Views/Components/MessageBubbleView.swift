//
//  MessageBubbleView.swift
//  Prism
//
//  Based on Foundation-Models-Framework-Example
//

import SwiftUI
import FoundationModels
#if os(macOS)
import AppKit
#else
import UIKit
#endif

struct MessageBubbleView: View {
    let message: ChatMessage
    @Environment(ChatViewModel.self) var viewModel

    /// Minimum hit target for the feedback buttons.
#if os(macOS)
    private static let feedbackTargetSize: CGFloat = 28
#else
    private static let feedbackTargetSize: CGFloat = 44
#endif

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
    }

    private var messageContent: some View {
        VStack(alignment: message.isFromUser ? .trailing : .leading, spacing: Spacing.xSmall) {
            MarkdownTextView(content: String(message.content.characters))
                .padding(.horizontal, Spacing.medium)
                .padding(.vertical, Spacing.small)
                .background(
                    message.isFromUser ?
                    Color.accentColor : Color.gray.opacity(0.2)
                )
                .foregroundStyle(
                    message.isFromUser ? .white : .primary
                )
                .clipShape(RoundedRectangle(cornerRadius: CornerRadius.large))
                .contextMenu {
                    Button {
                        copyToPasteboard(String(message.content.characters))
                    } label: {
                        Label("Copy", systemImage: "doc.on.doc")
                    }
                }

            if message.timestamp != nil || (!message.isFromUser && message.entryID != nil) {
                HStack(spacing: Spacing.small) {
                    if let timestamp = message.timestamp {
                        Text(timestamp, style: .relative)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }

                    if !message.isFromUser, let entryID = message.entryID {
                        // Feedback buttons for AI responses
                        HStack(spacing: 0) {
                            if let sentiment = viewModel.getFeedback(for: entryID) {
                                Image(systemName: sentiment == .positive ? "hand.thumbsup.fill" : "hand.thumbsdown.fill")
                                    .font(.caption2)
                                    .foregroundStyle(sentiment == .positive ? .green : .red)
                                    .frame(width: Self.feedbackTargetSize, height: Self.feedbackTargetSize)
                                    .accessibilityLabel(sentiment == .positive ? "Positive feedback submitted" : "Negative feedback submitted")
                            } else {
                                Button {
                                    viewModel.submitFeedback(for: entryID, sentiment: .positive)
                                } label: {
                                    Image(systemName: "hand.thumbsup")
                                        .font(.caption2)
                                        .frame(width: Self.feedbackTargetSize, height: Self.feedbackTargetSize)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .foregroundStyle(.secondary)
                                .accessibilityLabel("Thumbs up")

                                Button {
                                    viewModel.submitFeedback(for: entryID, sentiment: .negative)
                                } label: {
                                    Image(systemName: "hand.thumbsdown")
                                        .font(.caption2)
                                        .frame(width: Self.feedbackTargetSize, height: Self.feedbackTargetSize)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .foregroundStyle(.secondary)
                                .accessibilityLabel("Thumbs down")
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: 680, alignment: message.isFromUser ? .trailing : .leading)
    }

    private func copyToPasteboard(_ text: String) {
#if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
#else
        UIPasteboard.general.string = text
#endif
    }
}
