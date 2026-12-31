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
        let standardASCII = Self.usesStandardASCIIFolding(localeID: localeID)
        let foldedQuery = Self.foldForSearch(query, locale: locale, standardASCII: standardASCII)
        guard !foldedQuery.isEmpty else { return [] }
        let queryIsASCII = Self.isPureASCII(foldedQuery)
        return chats.filter { chat in
            let fields = searchFields(
                for: chat,
                locale: locale,
                localeID: localeID,
                standardASCII: standardASCII
            )
            return fields.contains { field in
                if queryIsASCII && field.isASCII {
                    return Self.containsASCIISubstring(haystack: field.text, needle: foldedQuery)
                }
                return field.text.range(of: foldedQuery) != nil
            }
        }
    }

    private struct FoldedField {
        let text: String
        let isASCII: Bool
    }

    @ObservationIgnored private var foldedSearchFieldsCache: [UUID: (localeID: String, fields: [FoldedField])] = [:]

    private func searchFields(
        for chat: StoredChat,
        locale: Locale,
        localeID: String,
        standardASCII: Bool
    ) -> [FoldedField] {
        if let cached = foldedSearchFieldsCache[chat.id], cached.localeID == localeID {
            return cached.fields
        }
        var fields: [FoldedField] = []
        fields.reserveCapacity(chat.messages.count + 1)
        let foldedTitle = Self.foldForSearch(chat.title, locale: locale, standardASCII: standardASCII)
        fields.append(FoldedField(text: foldedTitle, isASCII: Self.isPureASCII(foldedTitle)))
        for message in chat.messages {
            let foldedText = Self.foldForSearch(message.text, locale: locale, standardASCII: standardASCII)
            fields.append(FoldedField(text: foldedText, isASCII: Self.isPureASCII(foldedText)))
        }
        foldedSearchFieldsCache[chat.id] = (localeID, fields)
        return fields
    }

    /// True for locales where ASCII `A...Z` folds 1:1 to `a...z` (excluding Turkic/Lithuanian `I` rules).
    static func usesStandardASCIIFolding(localeID: String) -> Bool {
        let lower = localeID.prefix(3).lowercased()
        for code in ["tr", "az", "lt"] {
            if lower == code || lower.hasPrefix(code + "_") || lower.hasPrefix(code + "-") {
                return false
            }
        }
        return true
    }

    static func isPureASCII(_ text: String) -> Bool {
        for byte in text.utf8 where byte >= 0x80 {
            return false
        }
        return true
    }

    /// Folds pure-ASCII text in standard locales without ObjC/ICU bridging, falling back to `String.folding` for non-ASCII or special locales.
    static func foldForSearch(_ text: String, locale: Locale, standardASCII: Bool) -> String {
        guard standardASCII else {
            return text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: locale)
        }
        var hasUppercase = false
        for byte in text.utf8 {
            if byte >= 0x80 {
                return text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: locale)
            }
            if byte >= UInt8(ascii: "A") && byte <= UInt8(ascii: "Z") {
                hasUppercase = true
            }
        }
        guard hasUppercase else { return text }
        var lowered = [UInt8]()
        lowered.reserveCapacity(text.utf8.count)
        for byte in text.utf8 {
            lowered.append((byte >= UInt8(ascii: "A") && byte <= UInt8(ascii: "Z")) ? (byte | 0x20) : byte)
        }
        return String(decoding: lowered, as: UTF8.self)
    }

    /// Pure-UTF8 substring match avoiding `String -> NSString` bridging when both strings are pure ASCII.
    static func containsASCIISubstring(haystack: String, needle: String) -> Bool {
        let nCount = needle.utf8.count
        if nCount == 0 { return false }
        let hCount = haystack.utf8.count
        if nCount > hCount { return false }
        if let matched = haystack.utf8.withContiguousStorageIfAvailable({ hBuf in
            needle.utf8.withContiguousStorageIfAvailable { nBuf in
                let first = nBuf[0]
                let limit = hCount - nCount
                var i = 0
                while i <= limit {
                    if hBuf[i] == first {
                        if nCount == 1 || memcmp(hBuf.baseAddress! + i + 1, nBuf.baseAddress! + 1, nCount - 1) == 0 {
                            return true
                        }
                    }
                    i += 1
                }
                return false
            }
        }), let result = matched {
            return result
        }
        return haystack.range(of: needle, options: .literal) != nil
    }

    // MARK: - Windows

    /// Returns false if another window has the chat.
    func claim(_ id: UUID, for owner: any ChatOwner) -> Bool {
        guard !isOpenElsewhere(id, for: owner) else { return false }
        claims[id] = Claim(owner: owner)
        return true
    }

    func releaseClaims(of owner: any ChatOwner) {
        var keysToRemove: [UUID] = []
        for (id, claim) in claims where claim.owner == nil || claim.owner === owner {
            keysToRemove.append(id)
        }
        guard !keysToRemove.isEmpty else { return }
        for id in keysToRemove {
            claims[id] = nil
        }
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
        foldedSearchFieldsCache[id] = nil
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
        foldedSearchFieldsCache = foldedSearchFieldsCache.filter { remainingIDs.contains($0.key) }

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
        foldedSearchFieldsCache[chat.id] = nil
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
        if let scene = ScreenshotSeed.scene {
            return ScreenshotSeed.library(for: scene)
        }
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
