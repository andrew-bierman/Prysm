//
//  ChatInputView.swift
//  Prism
//
//  Based on Foundation-Models-Framework-Example
//

import SwiftUI

@available(iOS 26.0, macOS 26.0, visionOS 26.0, *)
struct ChatInputView: View {
    @Binding var messageText: String
    @Environment(ChatViewModel.self) var chatViewModel
    @FocusState.Binding var isTextFieldFocused: Bool
    @AppStorage("useCustomInstructions", store: PrysmPreferences.store) private var useCustomInstructions = false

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
                        .onSubmit {
                            sendMessage()
                        }
#if os(iOS)
                        .submitLabel(.send)
#endif

#if os(iOS)
                    if isTextFieldFocused {
                        Button {
                            isTextFieldFocused = false
                        } label: {
                            Label("Dismiss keyboard", systemImage: "keyboard.chevron.compact.down")
                                .labelStyle(.iconOnly)
                                .frame(minWidth: 44, minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
#endif

                    Button(action: sendMessage) {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.title2)
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(messageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Color.secondary : Color.accentColor)
                    }
                    .buttonStyle(.plain)
                    .disabled(
                        messageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                        chatViewModel.isLoading ||
                        chatViewModel.isSummarizing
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
        let trimmedMessage = messageText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedMessage.isEmpty else { return }

        messageText = ""
        isTextFieldFocused = true

        Task {
            await chatViewModel.sendMessage(trimmedMessage)
        }
    }
}