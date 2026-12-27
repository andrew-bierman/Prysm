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

        func hasResized(from old: Position) -> Bool {
            contentHeight != old.contentHeight || containerHeight != old.containerHeight
        }
    }

    private(set) var isFollowing = true
    /// Whether a scroll gesture is under way. New text must not pull against it.
    var isBeingScrolled = false

    var shouldScroll: Bool { isFollowing && !isBeingScrolled }

    mutating func update(from old: Position, to new: Position) {
        if new.isAtEnd {
            isFollowing = true
        } else if new.visibleEnd < old.visibleEnd, isBeingScrolled || !new.hasResized(from: old) {
            // Without a gesture, new text or the keyboard may have moved the end away.
            // During one it is the person, even if text arrives in the same update.
            isFollowing = false
        }
    }

    /// For something the person just did, such as sending a message.
    mutating func resume() {
        isFollowing = true
    }
}

extension ScrollFollowing.Position {
    /// The scroll view reaches behind the bars, the composer and the keyboard, which the
    /// insets measure. What is behind them is not visible.
    init(offset: CGFloat, contentHeight: CGFloat, scrollViewHeight: CGFloat, topInset: CGFloat, bottomInset: CGFloat) {
        self.init(
            visibleEnd: offset + scrollViewHeight - bottomInset,
            contentHeight: contentHeight,
            containerHeight: scrollViewHeight - topInset - bottomInset
        )
    }
}
