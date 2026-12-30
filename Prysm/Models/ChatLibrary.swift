//
//  ChatLibrary.swift
//  Prysm
//

import Foundation
import FoundationModels
import Observation

/// A window that shows one chat at a time.
protocol ChatOwner: AnyObject {
    /// Every chat was deleted, from this window or another one.
    func openChatWasDeleted()
}

/// Every saved chat, shared by all windows.
///
/// A chat belongs to the window that has it open. Other windows can neither
/// open, change nor delete it on its own; otherwise two windows would overwrite
/// each other's messages.
@Observable
final class ChatLibrary {

    /// Newest first. Until `hasLoadedAll`, only the chats used so far.
    private(set) var chats: [StoredChat] = []
    private(set) var hasLoadedAll: Bool

    /// O(1) lookup table mirroring `chats` by ID.
    @ObservationIgnored private var chatsByID: [UUID: StoredChat] = [:]

    /// Cached case- and diacritic-folded searchable fields per chat ID and locale.
    @ObservationIgnored private var foldedSearchFields: [UUID: (localeID: String, fields: [String])] = [:]

    /// Nil keeps chats in memory only.
    @ObservationIgnored private let store: ConversationStore?

    /// Weak, so that closing a window frees its chat.
    private struct Claim {
        weak var owner: (any ChatOwner)?
    }

    private var claims: [UUID: Claim] = [:]

    /// Remembered so that a late save cannot bring a deleted chat back.
    @ObservationIgnored private var deletedIDs: Set<UUID> = []

    /// Chats whose latest changes could not be written yet.
    private var unwrittenIDs: Set<UUID> = []

    var hasUnsavedChanges: Bool {
        !unwrittenIDs.isEmpty
    }

    init(store: ConversationStore? = nil) {
        self.store = store
        self.hasLoadedAll = store == nil
    }

    // MARK: - Loading

    /// Claims and returns the chat that was open last. Reads only that chat, so
    /// it can be shown without a delay. Nil means an empty chat was open, or
    /// that another window has the chat.
    func restoreLastChat(for owner: any ChatOwner) -> StoredChat? {
        guard let store else { return nil }
        let importedID = store.importEarlierChat()
        guard let id = store.loadOpenChatID() ?? importedID,
              !deletedIDs.contains(id),
              let chat = chat(id) ?? store.loadChat(id),
              claim(id, for: owner) else { return nil }
        insert(chat)
        // An imported chat has not been recorded as the open one yet
        setOpenChat(id)
        return chat
    }

    func loadAll() async {
        guard !hasLoadedAll, let store else { return }
        let loaded = await Task.detached { store.loadAllChats() }.value
        // Chats in memory can be newer than what was read
        var inserted = false
        for chat in loaded where chatsByID[chat.id] == nil && !deletedIDs.contains(chat.id) {
            chats.append(chat)
            chatsByID[chat.id] = chat
            inserted = true
        }
        if inserted {
            sortChats()
        }
        hasLoadedAll = true
    }

    func chat(_ id: UUID) -> StoredChat? {
        chatsByID[id]
    }

    // MARK: - Search

    /// Chats whose title or messages contain `text`, ignoring case and accents.
    /// Blank text matches nothing.
    func chats(matching text: String) -> [StoredChat] {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        let locale = Locale.current
        let localeID = locale.identifier
        let foldedQuery = query.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: locale)
        guard !foldedQuery.isEmpty else { return [] }
        return chats.filter { chat in
            let fields = searchFields(for: chat, locale: locale, localeID: localeID)
            return fields.contains { $0.range(of: foldedQuery) != nil }
        }
    }

    private func searchFields(for chat: StoredChat, locale: Locale, localeID: String) -> [String] {
        if let cached = foldedSearchFields[chat.id], cached.localeID == localeID {
            return cached.fields
        }
        var fields: [String] = []
        fields.reserveCapacity(chat.messages.count + 1)
        fields.append(chat.title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: locale))
        for message in chat.messages {
            fields.append(message.text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: locale))
        }
        foldedSearchFields[chat.id] = (localeID, fields)
        return fields
    }

    // MARK: - Windows

    /// Returns false if another window has the chat.
    func claim(_ id: UUID, for owner: any ChatOwner) -> Bool {
        guard !isOpenElsewhere(id, for: owner) else { return false }
        claims[id] = Claim(owner: owner)
        return true
    }

    func releaseClaims(of owner: any ChatOwner) {
        claims = claims.filter { $0.value.owner != nil && $0.value.owner !== owner }
    }

    func isOpenElsewhere(_ id: UUID, for owner: any ChatOwner) -> Bool {
        guard let current = claims[id]?.owner else { return false }
        return current !== owner
    }

    /// The chat to show at the next launch. Nil means an empty chat.
    func setOpenChat(_ id: UUID?) {
        store?.saveOpenChatID(id)
    }

    // MARK: - Changes

    /// Saves the messages in `entries`. A chat without messages is never saved.
    func save(_ entries: [Transcript.Entry], as id: UUID, for owner: any ChatOwner) {
        guard !deletedIDs.contains(id), claim(id, for: owner) else { return }
        let messages = entries.compactMap { StoredMessage(entry: $0) }
        guard !messages.isEmpty else { return }

        let now = Date()
        var chat = chat(id) ?? StoredChat(id: id, created: now, messages: [])
        guard chat.messages != messages || unwrittenIDs.contains(id) else { return }
        chat.messages = messages
        chat.updated = now
        if !chat.hasCustomTitle {
            chat.title = StoredChat.title(for: messages)
        }
        write(chat)
        setOpenChat(id)
    }

    /// Blank titles are ignored.
    func rename(_ id: UUID, to title: String, for owner: any ChatOwner) {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, !isOpenElsewhere(id, for: owner), var chat = chat(id) else { return }
        chat.title = title
        chat.hasCustomTitle = true
        write(chat)
    }

    /// Returns false if the chat is open in another window or could not be deleted.
    @discardableResult
    func delete(_ id: UUID, for owner: any ChatOwner) -> Bool {
        guard !isOpenElsewhere(id, for: owner), removeFile(id) else { return false }
        deletedIDs.insert(id)
        unwrittenIDs.remove(id)
        chatsByID[id] = nil
        foldedSearchFields[id] = nil
        chats.removeAll { $0.id == id }
        claims[id] = nil
        return true
    }

    /// Deletes every chat, including those open in any window, and has each
    /// window start an empty one. Files that could not be read are kept.
    /// Returns false if a chat could not be deleted; it is then still listed.
    @discardableResult
    func deleteAll() -> Bool {
        let owners = claims.values.compactMap(\.owner)
        // A chat that is still waiting for its first answer has only a claim
        deletedIDs.formUnion(claims.keys)
        claims = [:]

        let remaining = chats.filter { !removeFile($0.id) }
        let remainingIDs = Set(remaining.map(\.id))
        deletedIDs.formUnion(chats.map(\.id))
        deletedIDs.subtract(remainingIDs)
        unwrittenIDs.formIntersection(remainingIDs)
        chats = remaining
        chatsByID = Dictionary(uniqueKeysWithValues: remaining.map { ($0.id, $0) })
        foldedSearchFields = foldedSearchFields.filter { remainingIDs.contains($0.key) }

        setOpenChat(nil)
        owners.forEach { $0.openChatWasDeleted() }
        return remaining.isEmpty
    }

    // MARK: - Helpers

    private func write(_ chat: StoredChat) {
        insert(chat)
        unwrittenIDs.insert(chat.id)
        saveUnwrittenChats()
    }

    /// Chats that cannot be written stay in memory and are tried again with
    /// every later change to any chat, and when the app is opened or left.
    func saveUnwrittenChats() {
        for id in unwrittenIDs {
            guard let chat = chat(id) else { continue }
            if store?.save(chat) ?? true {
                unwrittenIDs.remove(id)
            }
        }
    }

    private func removeFile(_ id: UUID) -> Bool {
        store?.deleteChat(id) ?? true
    }

    private func insert(_ chat: StoredChat) {
        chatsByID[chat.id] = chat
        foldedSearchFields[chat.id] = nil
        if let existingIndex = chats.firstIndex(where: { $0.id == chat.id }) {
            chats.remove(at: existingIndex)
        }
        if chats.isEmpty || chat.updated >= chats[0].updated {
            chats.insert(chat, at: 0)
            return
        }
        var low = 0
        var high = chats.count
        while low < high {
            let mid = low + (high - low) / 2
            if chats[mid].updated >= chat.updated {
                low = mid + 1
            } else {
                high = mid
            }
        }
        chats.insert(chat, at: low)
    }

    private func sortChats() {
        chats.sort { $0.updated > $1.updated }
    }
}

extension ChatLibrary {
    /// The library the app launches with. Debug builds honour
    /// `ConversationSeed.storeLaunchArgument` and
    /// `ConversationSeed.emptyStoreLaunchArgument`; every other launch uses the
    /// user's chats.
    static func makeForLaunch(arguments: [String] = ProcessInfo.processInfo.arguments) -> ChatLibrary {
#if DEBUG
        switch ConversationSeed.storeRequest(in: arguments) {
        case .disk:
            if arguments.contains(ConversationSeed.emptyStoreLaunchArgument) {
                ConversationSeed.emptyDiskStore()
            }
            return ChatLibrary(store: ConversationSeed.diskStore)
        case .memory:
            return ChatLibrary()
        case nil:
            break
        }
        // A seeded chat must never join the user's own
        if ConversationSeed.isRequested(in: arguments) {
            return ChatLibrary()
        }
#endif
        return ChatLibrary(store: ConversationStore(
            directory: URL.applicationSupportDirectory.appending(path: "Conversation", directoryHint: .isDirectory)
        ))
    }
}
