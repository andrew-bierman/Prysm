//
//  ChatInputView.swift
//  Prism
//
//  Based on Foundation-Models-Framework-Example
//

import SwiftUI

struct ChatInputView: View {
    @Binding var messageText: String
    @Environment(ChatViewModel.self) var chatViewModel
    @FocusState.Binding var isTextFieldFocused: Bool
    @AppStorage("useCustomInstructions") private var useCustomInstructions = false

    var body: some View {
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
                    Button(action: chatViewModel.stopGenerating) {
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
                    Button(action: sendMessage) {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.title2)
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(trimmedMessage.isEmpty ? Color.secondary : Color.accentColor)
                            .messageActionTarget()
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Send message")
                    .accessibilityHint("Sends your message")
                    .help("Send message")
                    .disabled(trimmedMessage.isEmpty)
                }
            }
            .padding(Spacing.small)
            .prysmGlassSurface(cornerRadius: CornerRadius.pill, interactive: true)
            .padding()
        }
    }

    private var trimmedMessage: String {
        messageText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func sendMessage() {
        let message = trimmedMessage
        guard !chatViewModel.isGenerating, !message.isEmpty else { return }

        messageText = ""
        isTextFieldFocused = true

        Task {
            let wasHandled = await chatViewModel.sendMessage(message)
            // Give an unanswered message back, unless a new one has been started meanwhile.
            if !wasHandled && trimmedMessage.isEmpty {
                messageText = message
            }
        }
    }
}
