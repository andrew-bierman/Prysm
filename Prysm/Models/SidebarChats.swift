//
//  SidebarChats.swift
//  Prysm
//

import Foundation

/// The saved chats that a window's sidebar lists.
struct SidebarChats: Equatable {

    struct Row: Equatable, Identifiable {
        let id: UUID
        let title: String
        /// This window shows the chat.
        let isOpenNow: Bool
        /// Another window has the chat, so this one cannot open it.
        let isOpenElsewhere: Bool
    }

    static let defaultLimit = 8

    /// Newest first.
    let rows: [Row]

    /// Lists the newest chats. The open chat takes the last place if it is
    /// older than those, so the sidebar always shows where the window is.
    /// A limit below one lists nothing.
    init(library: ChatLibrary, openChatID: UUID, owner: any ChatOwner, limit: Int = SidebarChats.defaultLimit) {
        // `prefix` traps on a negative length, and a limit of zero has no place for the open chat
        guard limit > 0 else {
            rows = []
            return
        }
        var chats = Array(library.chats.prefix(limit))
        if let openChat = library.chat(openChatID), !chats.contains(where: { $0.id == openChatID }) {
            _ = chats.popLast()
            chats.append(openChat)
        }
        rows = chats.map { chat in
            Row(
                id: chat.id,
                title: chat.title,
                isOpenNow: chat.id == openChatID,
                isOpenElsewhere: library.isOpenElsewhere(chat.id, for: owner)
            )
        }
    }
}
