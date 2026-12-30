//
//  ScrollFollowing.swift
//  Prysm
//

import CoreGraphics
import Foundation

/// Whether the chat keeps scrolling to new text. It does until the person
/// scrolls up to read something, and again once they return to the end.
nonisolated struct ScrollFollowing: Equatable, Sendable {

    nonisolated struct Position: Equatable, Sendable {
        static let endThreshold: CGFloat = 60
        static let resizeTolerance: CGFloat = 0.5

        /// The lowest point of the content that is visible.
        var visibleEnd: CGFloat
        var contentHeight: CGFloat
        /// The height left for content, which the keyboard and the composer reduce.
        var containerHeight: CGFloat

        /// Clamped distance from the bottom of the scroll content (`0` for non-finite geometry).
        var distanceFromEnd: CGFloat {
            guard contentHeight.isFinite, visibleEnd.isFinite else { return 0 }
            return max(0, contentHeight - visibleEnd)
        }

        /// Allows for the space below the last message.
        var isAtEnd: Bool {
            guard contentHeight.isFinite, visibleEnd.isFinite else { return true }
            return contentHeight - visibleEnd < Self.endThreshold
        }

        func hasResized(from old: Position) -> Bool {
            abs(contentHeight - old.contentHeight) > Self.resizeTolerance
                || abs(containerHeight - old.containerHeight) > Self.resizeTolerance
        }
    }

    private(set) var isFollowing = true
    /// Whether a scroll gesture is under way. New text must not pull against it.
    var isBeingScrolled = false
    /// Whether the chat itself is scrolling to new text. As that starts, SwiftUI
    /// reports an earlier position, which is not the person scrolling up.
    var isAnimating = false

    var shouldScroll: Bool { isFollowing && !isBeingScrolled }

    /// True while the person has scrolled away from the bottom of the transcript.
    var showsJumpToBottom: Bool { !isFollowing }

    mutating func update(from old: Position, to new: Position) {
        if new.isAtEnd {
            isFollowing = true
        } else if new.visibleEnd < old.visibleEnd, isBeingScrolled || !(isAnimating || new.hasResized(from: old)) {
            // Without a gesture, new text or the keyboard may have moved the end away.
            // During one it is the person, even if text arrives in the same update.
            isFollowing = false
        }
    }

    /// For something the person just did, such as sending a message.
    mutating func resume() {
        isFollowing = true
    }

    /// Re-engages bottom following when the person taps the jump-to-bottom control.
    mutating func jumpToBottom() {
        isFollowing = true
        isBeingScrolled = false
    }
}
