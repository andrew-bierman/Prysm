//
//  ChatsView.swift
//  Prysm
//
//  Saved chats: open, search, rename and delete
//

import SwiftUI

struct ChatsView: View {
    /// What a search depends on. A change to either starts a new one.
    nonisolated private struct SearchRequest: Equatable, Sendable {
        let text: String
        let chats: [StoredChat]

        var isBlank: Bool {
            text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    private struct FinishedSearch {
        let request: SearchRequest
        let results: [UUID: ChatSearchResult]
    }

    /// Typing pauses for this long before a search starts.
    private static let searchDelay: Duration = .milliseconds(150)

    let viewModel: ChatViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""
    /// Stays on screen until the next search has finished, so that the list
    /// never claims to have no results for text it has not looked for yet.
    @State private var finishedSearch: FinishedSearch?
    @State private var chatToRename: StoredChat?
    @State private var newTitle = ""
    @State private var chatToDelete: StoredChat?
    @State private var showDeleteFailedAlert = false

    private var library: ChatLibrary { viewModel.library }

    private var searchRequest: SearchRequest {
        SearchRequest(text: searchText, chats: library.chats)
    }

    var body: some View {
        let request = searchRequest
        let search = request.isBlank ? nil : finishedSearch
        // Taken from the library, so a renamed or deleted chat is never out of date
        let shownChats = search.map { search in
            library.chats.filter { search.results[$0.id] != nil }
        } ?? library.chats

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
                            row(for: chat, snippet: search?.results[chat.id]?.snippet)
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
                    } else if let search {
                        if search.request.chats == library.chats {
                            ContentUnavailableView.search(text: search.request.text)
                        } else {
                            // Chats were added or removed since, and are being searched
                            ProgressView()
                        }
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
#if DEBUG
            if ScreenshotSeed.scene == .history {
                searchText = "plan"
            }
#endif
        }
        .task(id: request) {
            await runSearch(for: request)
        }
#if os(macOS)
        .frame(minWidth: 420, minHeight: 500)
#endif
    }

    private func runSearch(for request: SearchRequest) async {
        guard !request.isBlank else {
            finishedSearch = nil
            return
        }
        // Throws if the text or the chats change in the meantime
        guard (try? await Task.sleep(for: Self.searchDelay)) != nil,
              let results = await ChatSearch.resultsInBackground(for: request.text, in: request.chats),
              !Task.isCancelled else { return }
        finishedSearch = FinishedSearch(
            request: request,
            results: Dictionary(results.map { ($0.chatID, $0) }, uniquingKeysWith: { first, _ in first })
        )
    }

    /// `snippet` is the passage that a search found.
    private func row(for chat: StoredChat, snippet: String?) -> some View {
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
                if let snippet {
                    Text(snippet)
                        .foregroundStyle(.secondaryText)
                        .lineLimit(2)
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
