//
//  ChatsView.swift
//  Prysm
//
//  Saved chats: open, search, rename and delete
//

import SwiftUI

struct ChatsView: View {
    let viewModel: ChatViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""
    @State private var chatToRename: StoredChat?
    @State private var newTitle = ""
    @State private var chatToDelete: StoredChat?

    private var library: ChatLibrary { viewModel.library }

    private var isSearching: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var shownChats: [StoredChat] {
        isSearching ? library.chats(matching: searchText) : library.chats
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(ChatDaySection.sections(for: shownChats)) { section in
                    Section(section.title) {
                        ForEach(section.chats) { chat in
                            row(for: chat)
                        }
                    }
                }
            }
            .overlay {
                if shownChats.isEmpty {
                    if !library.hasLoadedAll {
                        ProgressView()
                    } else if isSearching {
                        ContentUnavailableView.search(text: searchText)
                    } else {
                        ContentUnavailableView(
                            "No Saved Chats",
                            systemImage: "bubble.left.and.bubble.right",
                            description: Text("A chat is saved here after its first answer.")
                        )
                    }
                }
            }
            .searchable(text: $searchText, prompt: "Search chats")
            .navigationTitle("Chats")
#if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
#endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        dismiss()
                    }
                }
            }
            .alert("Rename Chat", isPresented: isPresented($chatToRename), presenting: chatToRename) { chat in
                TextField("Name", text: $newTitle)
                Button("Cancel", role: .cancel) { }
                Button("Rename") {
                    library.rename(chat.id, to: newTitle, for: viewModel)
                }
            }
            .alert("Delete Chat?", isPresented: isPresented($chatToDelete), presenting: chatToDelete) { chat in
                Button("Cancel", role: .cancel) { }
                Button("Delete", role: .destructive) {
                    viewModel.deleteChat(chat.id)
                }
            } message: { chat in
                Text("“\(chat.title)” will be deleted. This action cannot be undone.")
            }
        }
        .task {
            await library.loadAll()
        }
#if os(macOS)
        .frame(minWidth: 420, minHeight: 500)
#endif
    }

    private func row(for chat: StoredChat) -> some View {
        let isOpenElsewhere = library.isOpenElsewhere(chat.id, for: viewModel)
        return Button {
            if viewModel.openChat(chat.id) {
                dismiss()
            }
        } label: {
            LabeledContent {
                if chat.id == viewModel.chatID {
                    Image(systemName: "checkmark")
                        .foregroundStyle(.tint)
                        .accessibilityLabel("Open now")
                }
            } label: {
                Text(chat.title)
                    .lineLimit(2)
                if isOpenElsewhere {
                    Text("Open in another window")
                } else {
                    Text(chat.updated, format: .dateTime.hour().minute())
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isOpenElsewhere)
        .swipeActions {
            if !isOpenElsewhere {
                deleteButton(for: chat)
                renameButton(for: chat)
            }
        }
        .contextMenu {
            if !isOpenElsewhere {
                renameButton(for: chat)
                deleteButton(for: chat)
            }
        }
    }

    private func renameButton(for chat: StoredChat) -> some View {
        Button {
            newTitle = chat.title
            chatToRename = chat
        } label: {
            Label("Rename", systemImage: "pencil")
        }
    }

    /// Asks first, so it does not have the destructive role: a swipe action
    /// with that role removes its row at once.
    private func deleteButton(for chat: StoredChat) -> some View {
        Button {
            chatToDelete = chat
        } label: {
            Label("Delete", systemImage: "trash")
        }
        .tint(.red)
    }

    private func isPresented(_ chat: Binding<StoredChat?>) -> Binding<Bool> {
        Binding(
            get: { chat.wrappedValue != nil },
            set: { if !$0 { chat.wrappedValue = nil } }
        )
    }
}

#Preview {
    ChatsView(viewModel: ChatViewModel())
}
