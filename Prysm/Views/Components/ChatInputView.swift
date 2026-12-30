//
//  ChatInputView.swift
//  Prism
//
//  Based on Foundation-Models-Framework-Example
//

import Foundation
import SwiftUI

struct ChatInputView: View {
    @Binding var messageText: String
    @Environment(ChatViewModel.self) var chatViewModel
    @FocusState.Binding var isTextFieldFocused: Bool
    @AppStorage("useCustomInstructions") private var useCustomInstructions = false
    @State private var isSubmitting = false
    @State private var actionFeedbackTrigger = 0

    private var hasSendableText: Bool {
        messageText.contains { !$0.isWhitespace && !$0.isNewline }
    }

    var body: some View {
        PrysmGlassContainer(spacing: Spacing.xSmall) {
            VStack(spacing: 0) {
                if useCustomInstructions {
                    HStack(spacing: Spacing.xSmall) {
                        Image(systemName: "wand.and.stars")
                            .font(.caption2)
                            .accessibilityHidden(true)
                        Text("Custom instructions active")
                            .font(.caption2)
                    }
                    .foregroundStyle(.secondaryText)
                    .padding(.horizontal, Spacing.small)
                    .padding(.vertical, 4)
                    .prysmGlassSurface(cornerRadius: CornerRadius.pill)
                    .padding(.horizontal)
                    .padding(.bottom, 4)
                    .accessibilityElement(children: .combine)
                }

                HStack(alignment: .center, spacing: Spacing.small) {
                    TextField("Type your message...", text: $messageText, axis: .vertical)
                        .textFieldStyle(.plain)
                        .lineLimit(1...5)
                        .focused($isTextFieldFocused)
                        .accessibilityLabel("Message input")
                        .onSubmit {
                            sendMessage()
                        }
#if os(iOS)
                        .submitLabel(.send)
#endif

                    if chatViewModel.isGenerating {
                        Button {
                            actionFeedbackTrigger += 1
                            chatViewModel.stopGenerating()
                        } label: {
                            Image(systemName: "stop.circle.fill")
                                .font(.title2)
                                .symbolRenderingMode(.hierarchical)
                                .foregroundStyle(Color.accentColor)
                                .messageActionTarget()
                        }
                        .buttonStyle(.plain)
                        .keyboardShortcut(.cancelAction)
                        .accessibilityLabel("Stop generating")
                        .accessibilityHint("Stops generating the response")
                        .help("Stop generating")
                    } else {
                        let canSend = hasSendableText && !isSubmitting
                        Button(action: sendMessage) {
                            Image(systemName: "arrow.up.circle.fill")
                                .font(.title2)
                                .symbolRenderingMode(.hierarchical)
                                .foregroundStyle(canSend ? Color.accentColor : Color.secondary)
                                .messageActionTarget()
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Send message")
                        .accessibilityHint("Sends your message")
                        .help("Send message")
                        .disabled(!canSend)
                    }
                }
                .padding(Spacing.small)
                .prysmGlassSurface(cornerRadius: CornerRadius.pill, interactive: true)
                .sensoryFeedback(.impact(flexibility: .soft), trigger: actionFeedbackTrigger)
                .padding()
            }
        }
    }

    private func sendMessage() {
        guard !chatViewModel.isGenerating, !isSubmitting, hasSendableText else { return }
        let message = messageText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !message.isEmpty else { return }

        actionFeedbackTrigger += 1
        isSubmitting = true
        messageText = ""
        isTextFieldFocused = true

        Task { @MainActor in
            defer { isSubmitting = false }
            let wasHandled = await chatViewModel.sendMessage(message)
            // Give an unanswered message back, unless a new one has been started meanwhile.
            if !wasHandled && !hasSendableText {
                messageText = message
            }
        }
    }
}
