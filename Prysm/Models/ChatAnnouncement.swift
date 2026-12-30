//
//  ChatAnnouncement.swift
//  Prysm
//

import Accessibility

/// What VoiceOver says when an answer ends. Said once per answer, never while
/// its text is still arriving.
nonisolated enum ChatAnnouncement: String, Sendable {
    case finished = "Answer finished"
    case stopped = "Answer stopped"
    case failed = "Answer failed"

    @MainActor
    func post() {
        AccessibilityNotification.Announcement(rawValue).post()
    }
}
