//
//  SidebarView.swift
//  Prism
//
//  Based on Foundation-Models-Framework-Example
//

import SwiftUI

struct SidebarView: View {
    @Binding var selection: TabSelection?
    let viewModel: ChatViewModel
    @Environment(NavigationCoordinator.self) private var navigationCoordinator

    private var recentChats: [SidebarChats.Row] {
        SidebarChats(library: viewModel.library, openChatID: viewModel.chatID, owner: viewModel).rows
    }

    var body: some View {
        let chats = recentChats
        List(selection: $selection) {
            Section {
                row(for: .chat)
            }

            if !chats.isEmpty {
                Section("Recent") {
                    ForEach(chats) { chat in
                        row(for: chat)
                    }
                }
            }

            Section("Configuration") {
                row(for: .assistant)
                row(for: .model)
            }

            Section {
                row(for: .settings)
            }
        }
        .navigationTitle(AppConfig.appName)
#if os(macOS)
        .navigationSplitViewColumnWidth(min: 250, ideal: 280, max: 350)
#endif
        .listStyle(.sidebar)
    }

    private func row(for tab: TabSelection) -> some View {
        NavigationLink(value: tab) {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tab.displayName)
                        .font(.body)
                    Text(tab.description)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } icon: {
                Image(systemName: tab.systemImage)
                    .symbolRenderingMode(.multicolor)
            }
        }
    }

    /// A button, not a selectable row: the list's selection is a section of the app.
    private func row(for chat: SidebarChats.Row) -> some View {
        Button {
            if viewModel.openChat(chat.id) {
                navigationCoordinator.navigate(to: .chat)
            }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(chat.title)
                        .lineLimit(2)
                    if chat.isOpenElsewhere {
                        Text("Open in another window")
                            .font(.caption)
                            .foregroundStyle(.secondaryText)
                    }
                }
                Spacer(minLength: 0)
                if chat.isOpenNow {
                    Image(systemName: "checkmark")
                        .foregroundStyle(.tint)
                        .accessibilityLabel("Open now")
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(chat.isOpenElsewhere)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(chat.isOpenNow ? .isSelected : [])
    }
}

#Preview {
    SidebarView(selection: .constant(.chat), viewModel: ChatViewModel())
        .environment(NavigationCoordinator())
}
