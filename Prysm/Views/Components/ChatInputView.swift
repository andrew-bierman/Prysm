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
                    Text("Custom instructions active")
                        .font(.caption2)
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal)
                .padding(.bottom, 4)
            }

            HStack(alignment: .bottom, spacing: Spacing.small) {
                HStack(alignment: .bottom, spacing: Spacing.small) {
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

                    Button(action: sendMessage) {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.title2)
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(messageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Color.secondary : Color.accentColor)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Send message")
                    .help("Send message")
                    .disabled(
                        messageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                        chatViewModel.isLoading ||
                        chatViewModel.isSummarizing ||
                        chatViewModel.isApplyingWindow
                    )
                }
                .padding(Spacing.small)
                .background(.regularMaterial)
                .clipShape(RoundedRectangle(cornerRadius: CornerRadius.pill))
            }
            .padding()
        }
    }

    private func sendMessage() {
        guard !chatViewModel.isLoading,
              !chatViewModel.isSummarizing,
              !chatViewModel.isApplyingWindow else { return }

        let trimmedMessage = messageText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedMessage.isEmpty else { return }

        messageText = ""
        isTextFieldFocused = true

        Task {
            let wasHandled = await chatViewModel.sendMessage(trimmedMessage)
            // Give a failed message back, unless a new one has been started meanwhile.
            if !wasHandled && messageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                messageText = trimmedMessage
            }
        }
    }
}