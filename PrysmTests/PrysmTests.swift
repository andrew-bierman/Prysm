//
//  PrysmTests.swift
//  PrysmTests
//
//  Created by Andrew Bierman on 10/15/25.
//

import CoreGraphics
import Foundation
import Testing
@testable import Prysm

@MainActor
struct PrysmTests {

    @Test("ScrollFollowing ignores sub-pixel contentHeight jitter when user scrolls up and handles non-finite geometry")
    func scrollFollowingSubPixelJitterAndNonFinite() {
        var following = ScrollFollowing()
        let bottom = ScrollFollowing.Position(visibleEnd: 960, contentHeight: 1000, containerHeight: 600)
        #expect(bottom.isAtEnd)
        #expect(bottom.distanceFromEnd == 40)

        // Sub-pixel layout refinement (< 0.5pt) during momentum scroll up must still release auto-follow.
        let scrolledUpWithSubPixelJitter = ScrollFollowing.Position(
            visibleEnd: 820,
            contentHeight: 1000.2,
            containerHeight: 600
        )
        #expect(!scrolledUpWithSubPixelJitter.hasResized(from: bottom))
        following.update(from: bottom, to: scrolledUpWithSubPixelJitter)
        #expect(!following.isFollowing)
        #expect(!following.shouldScroll)

        // Returning to bottom re-enables auto-follow.
        following.update(from: scrolledUpWithSubPixelJitter, to: bottom)
        #expect(following.isFollowing)

        let nonFinite = ScrollFollowing.Position(visibleEnd: .nan, contentHeight: .nan, containerHeight: 0)
        #expect(nonFinite.isAtEnd)
        #expect(nonFinite.distanceFromEnd == 0)
    }
}
