//
//  ConversationStore.swift
//  Prysm
//

import Foundation
import FoundationModels
import os

/// One visible chat message in its on-disk form.
nonisolated struct StoredMessage: Codable, Equatable, Sendable {
    nonisolated enum Role: String, Codable, Sendable {
        case user, assistant
    }

    let id: String
    let role: Role
    let text: String

    init(id: String, role: Role, text: String) {
        self.id = id
        self.role = role
        self.text = text
    }

    /// Nil for anything that is not a prompt or response with text.
    init?(entry: Transcript.Entry) {
        let role: Role
        let segments: [Transcript.Segment]
        switch entry {
        case .prompt(let prompt):
            role = .user
            segments = prompt.segments
        case .response(let response):
            role = .assistant
            segments = response.segments
        default:
            return nil
        }

        let text = segments.compactMap { segment -> String? in
            guard case .text(let textSegment) = segment, !textSegment.content.isEmpty else { return nil }
            return textSegment.content
        }.joined(separator: " ")
        guard !text.isEmpty else { return nil }

        self.init(id: entry.id, role: role, text: text)
    }

    /// Rebuilt with the same ID so display de-duplication keeps working.
    var entry: Transcript.Entry {
        let segments: [Transcript.Segment] = [.text(Transcript.TextSegment(content: text))]
        switch role {
        case .user:
            return .prompt(Transcript.Prompt(id: id, segments: segments))
        case .assistant:
            return .response(Transcript.Response(id: id, assetIDs: [], segments: segments))
        }
    }
}

/// The one chat that earlier versions of the app saved. Only read, to import it.
nonisolated struct StoredConversation: Codable, Equatable, Sendable {
    static let currentVersion = 1

    var version: Int
    var messages: [StoredMessage]
}

nonisolated private struct UnsupportedStoredChatVersionError: Error {
    let version: Int
}

/// A saved chat in its on-disk form.
nonisolated struct StoredChat: Codable, Equatable, Identifiable, Sendable {
    static let currentVersion = 2
    private static let maximumTitleLength = 80

    private enum CodingKeys: String, CodingKey {
        case version, id, title, hasCustomTitle, created, updated, messages
    }

    private(set) var version = currentVersion
    let id: UUID
    var title: String
    /// Set by renaming. The title otherwise follows the first message.
    var hasCustomTitle = false
    let created: Date
    /// When the messages last changed.
    var updated: Date
    var messages: [StoredMessage]

    init(id: UUID, created: Date, messages: [StoredMessage]) {
        self.id = id
        self.title = Self.title(for: messages)
        self.created = created
        self.updated = created
        self.messages = messages
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedVersion = try container.decode(Int.self, forKey: .version)
        guard decodedVersion == Self.currentVersion else {
            throw UnsupportedStoredChatVersionError(version: decodedVersion)
        }
        version = decodedVersion
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        hasCustomTitle = try container.decodeIfPresent(Bool.self, forKey: .hasCustomTitle) ?? false
        created = try container.decode(Date.self, forKey: .created)
        updated = try container.decode(Date.self, forKey: .updated)
        messages = try container.decode([StoredMessage].self, forKey: .messages)
    }

    /// The first message on one line, shortened if it is very long.
    static func title(for messages: [StoredMessage]) -> String {
        let text = (messages.first { $0.role == .user } ?? messages.first)?.text ?? ""
        let words = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !words.isEmpty else { return "Untitled Chat" }
        guard words.count > maximumTitleLength else { return words }
        return words.prefix(maximumTitleLength).trimmingCharacters(in: .whitespaces) + "…"
    }
}

/// Reads and writes saved chats: one file each, so that a damaged file cannot
/// affect other chats. A file that cannot be read is left where it is.
nonisolated struct ConversationStore: Sendable {

    /// The chat that earlier versions saved always gets this id, so an import
    /// that was interrupted is recognised instead of repeated.
    static let importedChatID = UUID(uuidString: "5B1D2C64-6B0E-4C51-9C39-0D1E5A7F2C01")!

    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Prysm", category: "ConversationStore")
    private static let sharedEncoder = OSAllocatedUnfairLock(initialState: JSONEncoder())
    private static let preparedChatsPaths = OSAllocatedUnfairLock(initialState: Set<String>())

    /// Holds everything the store writes, and is kept out of backups.
    let directory: URL

    private var chatsDirectory: URL {
        directory.appendingPathComponent("chats", isDirectory: true)
    }

    /// Holds the id of the chat to show at the next launch.
    private var openChatURL: URL {
        directory.appendingPathComponent("open-chat.json", isDirectory: false)
    }

    /// Where earlier versions saved their only chat.
    var earlierChatURL: URL {
        directory.appendingPathComponent("conversation.json", isDirectory: false)
    }

    func fileURL(for id: UUID) -> URL {
        chatsDirectory.appendingPathComponent("\(id.uuidString).json", isDirectory: false)
    }

    // MARK: - Chats

    /// Nil if the file is missing, damaged, or from a later version.
    func loadChat(_ id: UUID) -> StoredChat? {
        loadChat(id, using: JSONDecoder())
    }

    private func loadChat(_ id: UUID, using decoder: JSONDecoder) -> StoredChat? {
        guard let data = read(fileURL(for: id)) else { return nil }
        do {
            var chat = try decoder.decode(StoredChat.self, from: data)
            // A copied file would otherwise list the same chat twice
            guard chat.id == id else { return nil }
            chat.messages = Self.removingRepeatedIDs(chat.messages)
            return chat
        } catch is UnsupportedStoredChatVersionError {
            return nil
        } catch {
            log(error, during: "load")
            return nil
        }
    }

    func loadAllChats() -> [StoredChat] {
        let files: [URL]
        do {
            files = try FileManager.default.contentsOfDirectory(at: chatsDirectory, includingPropertiesForKeys: nil)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return []
        } catch {
            log(error, during: "list")
            return []
        }
        let ids = files.compactMap { UUID(uuidString: $0.deletingPathExtension().lastPathComponent) }
        guard !ids.isEmpty else { return [] }
        if ids.count < 4 {
            let decoder = JSONDecoder()
            return ids.compactMap { loadChat($0, using: decoder) }
        }
        let workerCount = min(ids.count, max(1, ProcessInfo.processInfo.activeProcessorCount))
        let buckets = OSAllocatedUnfairLock(initialState: [[StoredChat]](repeating: [], count: workerCount))
        DispatchQueue.concurrentPerform(iterations: workerCount) { workerIndex in
            let decoder = JSONDecoder()
            var local: [StoredChat] = []
            for index in stride(from: workerIndex, to: ids.count, by: workerCount) {
                if let chat = loadChat(ids[index], using: decoder) {
                    local.append(chat)
                }
            }
            let workerChats = local
            buckets.withLock { $0[workerIndex] = workerChats }
        }
        return buckets.withLock { $0.flatMap(\.self) }
    }

    /// Returns false if the chat could not be written; an earlier copy is then unchanged.
    func save(_ chat: StoredChat) -> Bool {
        do {
            let encoded = try Self.encodeJSON(chat)
            try write(encoded, to: fileURL(for: chat.id))
            return true
        } catch {
            log(error, during: "save")
            return false
        }
    }

    /// Returns false if the file is still there.
    func deleteChat(_ id: UUID) -> Bool {
        remove(fileURL(for: id))
    }

    // MARK: - Open chat

    func loadOpenChatID() -> UUID? {
        read(openChatURL).flatMap { try? JSONDecoder().decode([UUID].self, from: $0).first }
    }

    /// Nil means an empty chat.
    func saveOpenChatID(_ id: UUID?) {
        guard let id else {
            _ = remove(openChatURL)
            return
        }
        do {
            let encoded = try Self.encodeJSON([id])
            try write(encoded, to: openChatURL)
        } catch {
            log(error, during: "save open chat")
        }
    }

    // MARK: - Import

    /// Brings in the chat an earlier version saved and returns its id. The old
    /// file is removed only after the new one has been read back unchanged.
    func importEarlierChat() -> UUID? {
        guard let data = read(earlierChatURL) else { return nil }
        let conversation: StoredConversation
        do {
            conversation = try JSONDecoder().decode(StoredConversation.self, from: data)
        } catch {
            log(error, during: "import")
            return nil
        }
        guard conversation.version == StoredConversation.currentVersion else { return nil }
        let messages = Self.removingRepeatedIDs(conversation.messages)
        guard !messages.isEmpty else { return nil }

        // An earlier import can have stopped, or failed, before removing the old file
        if let imported = loadChat(Self.importedChatID), imported.messages.starts(with: messages) {
            _ = remove(earlierChatURL)
            return imported.id
        }

        // Going back to an earlier version and forward again leaves a second chat to import
        let isIDFree = !FileManager.default.fileExists(atPath: fileURL(for: Self.importedChatID).path)
        if !isIDFree, let imported = loadAllChats().first(where: { $0.messages.starts(with: messages) }) {
            _ = remove(earlierChatURL)
            return imported.id
        }
        let attributes = try? FileManager.default.attributesOfItem(atPath: earlierChatURL.path)
        let chat = StoredChat(
            id: isIDFree ? Self.importedChatID : UUID(),
            created: attributes?[.modificationDate] as? Date ?? Date(),
            messages: messages
        )
        guard save(chat), loadChat(chat.id) == chat else { return nil }
        _ = remove(earlierChatURL)
        return chat.id
    }

    // MARK: - Files

    private static func encodeJSON<Value: Encodable & Sendable>(_ value: Value) throws -> Data {
        try sharedEncoder.withLock { encoder in
            try encoder.encode(value)
        }
    }

    /// IDs identify messages in the UI, so a damaged file must not repeat one.
    private static func removingRepeatedIDs(_ messages: [StoredMessage]) -> [StoredMessage] {
        var seen = Set<String>()
        return messages.filter { seen.insert($0.id).inserted }
    }

    private func read(_ url: URL) -> Data? {
        do {
            return try Data(contentsOf: url)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return nil
        } catch {
            log(error, during: "read")
            return nil
        }
    }

    /// Atomic, so a failed write leaves the previous file as it was.
    private func write(_ data: Data, to url: URL) throws {
        try prepareDirectory()
        try data.write(to: url, options: .atomic)
    }

    private func remove(_ url: URL) -> Bool {
        do {
            try FileManager.default.removeItem(at: url)
            return true
        } catch let error as CocoaError where error.code == .fileNoSuchFile {
            return true
        } catch {
            log(error, during: "delete")
            return false
        }
    }

    /// Creates the directories and keeps them out of backups. Throwing here stops
    /// the save, so chats are never written where a backup could pick them up.
    /// The directory is marked rather than each file because an atomic write
    /// replaces the file and would lose the mark.
    private func prepareDirectory() throws {
        let chatsPath = chatsDirectory.path
        if Self.preparedChatsPaths.withLock({ $0.contains(chatsPath) }) {
            var isDirectory: ObjCBool = false
            if FileManager.default.fileExists(atPath: chatsPath, isDirectory: &isDirectory),
               isDirectory.boolValue {
                return
            }
        }

        var directory = directory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)

        try FileManager.default.createDirectory(at: chatsDirectory, withIntermediateDirectories: true)
        _ = Self.preparedChatsPaths.withLock { $0.insert(chatsPath) }
    }

    /// Logs only the error's domain and code; a full description could quote
    /// the file's contents.
    private func log(_ error: any Error, during operation: String) {
        let nsError = error as NSError
        let domain = nsError.domain
        let code = nsError.code
        Self.logger.error("Conversation \(operation, privacy: .public) failed: \(domain, privacy: .public) \(code, privacy: .public)")
    }
}
