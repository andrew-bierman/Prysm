//
//  ChatAnnouncement.swift
//  Prysm
//

import Accessibility

/// What VoiceOver says when an answer ends. Said once per answer, never while
/// its text is still arriving.
enum ChatAnnouncement: String {
    case finished = "Answer finished"
    case stopped = "Answer stopped"
    case failed = "Answer failed"

    func post() {
        AccessibilityNotification.Announcement(rawValue).post()
    }
}
