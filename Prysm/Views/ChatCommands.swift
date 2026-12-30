//
//  ChatCommands.swift
//  Prysm
//

import SwiftUI

nonisolated private struct NavigationCoordinatorKey: FocusedValueKey {
    typealias Value = NavigationCoordinator
}

nonisolated private struct ChatViewModelKey: FocusedValueKey {
    typealias Value = ChatViewModel
}

/// What menu commands act on: the window in front.
extension FocusedValues {
    nonisolated var navigationCoordinator: NavigationCoordinator? {
        get { self[NavigationCoordinatorKey.self] }
        set { self[NavigationCoordinatorKey.self] = newValue }
    }

    nonisolated var chatViewModel: ChatViewModel? {
        get { self[ChatViewModelKey.self] }
        set { self[ChatViewModelKey.self] = newValue }
    }
}

struct ChatCommands: Commands {
    @FocusedValue(\.navigationCoordinator) private var navigationCoordinator
    @FocusedValue(\.chatViewModel) private var chatViewModel

    /// Produces the shareable Markdown representation of a saved chat for menu-bar copy commands.
    nonisolated static func copyableMarkdown(for savedChat: StoredChat?) -> String? {
        guard let savedChat, !savedChat.messages.isEmpty else { return nil }
        return ConversationExport(chat: savedChat).markdown
    }

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Button("New Chat") {
                chatViewModel?.startNewChat()
                navigationCoordinator?.navigate(to: .chat)
            }
            .keyboardShortcut("n", modifiers: [.command, .shift])
            .disabled(chatViewModel == nil)

            Button("Stop Generating") {
                chatViewModel?.stopGenerating()
            }
            .keyboardShortcut(".", modifiers: .command)
            .disabled(chatViewModel?.isGenerating != true)

            Divider()

            Button("Copy Conversation as Markdown") {
                if let markdown = Self.copyableMarkdown(for: chatViewModel?.savedChat) {
                    Pasteboard.copy(markdown)
                }
            }
            .keyboardShortcut("c", modifiers: [.command, .shift])
            .disabled(Self.copyableMarkdown(for: chatViewModel?.savedChat) == nil)
        }

        CommandMenu("Go") {
            ForEach(Array(TabSelection.allCases.enumerated()), id: \.element) { index, tab in
                Button(tab.displayName) {
                    navigationCoordinator?.navigate(to: tab)
                }
                .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                .disabled(navigationCoordinator == nil)
            }
        }
    }
}
