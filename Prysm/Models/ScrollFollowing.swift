//
//  ScrollFollowing.swift
//  Prysm
//

import Foundation

/// Whether the chat keeps scrolling to new text. It does until the person
/// scrolls up to read something, and again once they return to the end.
struct ScrollFollowing: Equatable {

    struct Position: Equatable {
        /// The lowest point of the content that is visible.
        var visibleEnd: CGFloat
        var contentHeight: CGFloat
        /// The height left for content, which the keyboard and the composer reduce.
        var containerHeight: CGFloat

        /// Allows for the space below the last message.
        var isAtEnd: Bool {
            contentHeight - visibleEnd < 60
        }
    }

    private(set) var isFollowing = true
    /// Whether a scroll gesture is under way. New text must not pull against it.
    var isBeingScrolled = false

    var shouldScroll: Bool { isFollowing && !isBeingScrolled }

    mutating func update(from old: Position, to new: Position) {
        if new.isAtEnd {
            isFollowing = true
        } else if new.visibleEnd < old.visibleEnd,
                  new.contentHeight == old.contentHeight,
                  new.containerHeight == old.containerHeight {
            // New text and the keyboard also move the end away; only this is scrolling up
            isFollowing = false
        }
    }

    /// For something the person just did, such as sending a message.
    mutating func resume() {
        isFollowing = true
    }
}
