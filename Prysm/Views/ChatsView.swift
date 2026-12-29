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
    @State private var showDeleteFailedAlert = false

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
                if library.hasUnsavedChanges {
                    Label(
                        "Some changes could not be saved. Free up storage and keep the app open.",
                        systemImage: "exclamationmark.triangle"
                    )
                }
                ForEach(ChatDaySection.sections(for: shownChats)) { section in
                    Section {
                        ForEach(section.chats) { chat in
                            row(for: chat)
                        }
                    } header: {
                        Text(section.title)
                            .foregroundStyle(.secondaryText)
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
                    Button("Close", systemImage: "xmark") {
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
                    showDeleteFailedAlert = !viewModel.deleteChat(chat.id)
                }
            } message: { chat in
                Text("“\(chat.title)” will be deleted. This action cannot be undone.")
            }
            .alert("The chat could not be deleted. Try again.", isPresented: $showDeleteFailedAlert) {
                Button("OK") { }
            }
        }
        .disablesVerticalToolbar()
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
                        .foregroundStyle(.secondaryText)
                } else {
                    Text(chat.updated, format: .dateTime.hour().minute())
                        .foregroundStyle(.secondaryText)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isOpenElsewhere)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(chat.id == viewModel.chatID ? .isSelected : [])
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
