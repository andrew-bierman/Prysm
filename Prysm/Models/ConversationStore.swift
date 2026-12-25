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

nonisolated struct StoredConversation: Codable, Equatable, Sendable {
    static let currentVersion = 1

    var version: Int
    var messages: [StoredMessage]
}

/// Saves the current chat to a file on this device.
///
/// Several windows can be open at once, so one owner at a time may use the
/// store; otherwise windows would overwrite each other's conversation.
final class ConversationStore {

    static let shared = ConversationStore(
        fileURL: URL.applicationSupportDirectory
            .appending(path: "Conversation", directoryHint: .isDirectory)
            .appending(path: "conversation.json", directoryHint: .notDirectory)
    )

    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Prysm", category: "ConversationStore")

    let fileURL: URL

    /// Weak so that closing the owning window frees the store for another.
    private weak var owner: AnyObject?

    init(fileURL: URL) {
        self.fileURL = fileURL
    }

    func claim(for owner: AnyObject) -> Bool {
        if self.owner == nil {
            self.owner = owner
        }
        return isOwned(by: owner)
    }

    func isOwned(by owner: AnyObject) -> Bool {
        self.owner === owner
    }

    /// The saved entries, or none if the file is missing or unreadable.
    func load() -> [Transcript.Entry] {
        do {
            let data = try Data(contentsOf: fileURL)
            let conversation = try JSONDecoder().decode(StoredConversation.self, from: data)
            guard conversation.version == StoredConversation.currentVersion else { return [] }

            // IDs identify messages in the UI, so a damaged file must not repeat one.
            var seen = Set<String>()
            return conversation.messages
                .filter { seen.insert($0.id).inserted }
                .map { $0.entry }
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return []
        } catch {
            log(error, during: "load")
            return []
        }
    }

    func save(_ entries: [Transcript.Entry]) {
        let conversation = StoredConversation(
            version: StoredConversation.currentVersion,
            messages: entries.compactMap { StoredMessage(entry: $0) }
        )
        do {
            let data = try JSONEncoder().encode(conversation)
            try prepareDirectory()
            try data.write(to: fileURL, options: .atomic)
        } catch {
            log(error, during: "save")
        }
    }

    func delete() {
        do {
            try FileManager.default.removeItem(at: fileURL)
        } catch let error as CocoaError where error.code == .fileNoSuchFile {
            // Nothing was saved.
        } catch {
            log(error, during: "delete")
        }
    }

    /// Creates the directory and keeps it out of backups. Throwing here stops
    /// the save, so chats are never written where a backup could pick them up.
    /// The directory is marked rather than the file because an atomic write
    /// replaces the file and would lose the mark.
    private func prepareDirectory() throws {
        var directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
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
