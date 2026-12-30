//
//  StreamingMarkdownAndScrollTests.swift
//  PrysmTests
//

import CoreGraphics
import Foundation
import Testing
@testable import Prysm

@MainActor
struct StreamingMarkdownAndScrollTests {
    @Test("ScrollFollowing exposes showsJumpToBottom and clears scroll state on jumpToBottom")
    func testScrollFollowingJumpToBottomLifecycle() {
        var following = ScrollFollowing()
        #expect(following.showsJumpToBottom == false)

        let bottom = ScrollFollowing.Position(visibleEnd: 1000, contentHeight: 1020, containerHeight: 600)
        let scrolledUp = ScrollFollowing.Position(visibleEnd: 700, contentHeight: 1020, containerHeight: 600)

        following.isBeingScrolled = true
        following.update(from: bottom, to: scrolledUp)
        #expect(following.isFollowing == false)
        #expect(following.showsJumpToBottom == true)
        #expect(following.shouldScroll == false)

        following.jumpToBottom()
        #expect(following.isFollowing == true)
        #expect(following.isBeingScrolled == false)
        #expect(following.showsJumpToBottom == false)
        #expect(following.shouldScroll == true)
    }

    @Test("MarkdownTextView equality tracks content and streaming state")
    func testMarkdownTextViewEquality() {
        let settledA = MarkdownTextView(content: "Hello **world**", isStreaming: false)
        let settledB = MarkdownTextView(content: "Hello **world**", isStreaming: false)
        let streaming = MarkdownTextView(content: "Hello **world**", isStreaming: true)
        let different = MarkdownTextView(content: "Hello **Prysm**", isStreaming: false)

        #expect(settledA == settledB)
        #expect(settledA != streaming)
        #expect(settledA != different)
    }

    @Test("MarkdownRenderer.codeLineCount counts empty, single-line, and multi-line code blocks accurately")
    func testCodeLineCount() {
        #expect(MarkdownRenderer.codeLineCount(in: "") == 0)
        #expect(MarkdownRenderer.codeLineCount(in: "let x = 1") == 1)
        #expect(MarkdownRenderer.codeLineCount(in: "line 1\nline 2\nline 3") == 3)
        #expect(MarkdownRenderer.codeLineCount(in: "a\n") == 2)
    }
}
