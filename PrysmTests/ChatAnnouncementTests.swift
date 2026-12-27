//
//  ChatAnnouncementTests.swift
//  PrysmTests
//
//  Testing what VoiceOver is told, and when the chat follows new text
//

import Testing
import Foundation
@testable import Prysm

@MainActor
struct ChatAnnouncementTests {

    private final class Recorder {
        var announcements: [ChatAnnouncement] = []
    }

    private func makeViewModel(
        _ service: ScriptedModelService,
        streams: Bool = true,
        _ recorder: Recorder
    ) -> ChatViewModel {
        let defaults = UserDefaults(suiteName: "PrysmTests.ChatAnnouncement.\(UUID().uuidString)")!
        defaults.set(streams, forKey: "streamResponses")
        return ChatViewModel(service: service, defaults: defaults) { recorder.announcements.append($0) }
    }

    private func wait(until isDone: () -> Bool) async {
        for _ in 0..<5000 where !isDone() {
            try? await Task.sleep(for: .milliseconds(2))
        }
        #expect(isDone())
    }

    @Test("A finished answer is announced once, not once per piece of text", arguments: [true, false])
    func testFinished(streams: Bool) async {
        let recorder = Recorder()
        let viewModel = makeViewModel(ScriptedModelService(), streams: streams, recorder)

        #expect(await viewModel.sendMessage("One"))
        #expect(recorder.announcements == [.finished])

        #expect(await viewModel.sendMessage("Two"))
        #expect(recorder.announcements == [.finished, .finished])
    }

    @Test("A failed answer is announced once")
    func testFailed() async {
        let recorder = Recorder()
        let viewModel = makeViewModel(ScriptedModelService(.failOnce), recorder)

        #expect(await !viewModel.sendMessage("One"))

        #expect(recorder.announcements == [.failed])
    }

    @Test("A stopped answer is announced once, and leaving a chat is not announced")
    func testStopped() async {
        let recorder = Recorder()
        let viewModel = makeViewModel(ScriptedModelService(.hold), recorder)

        let first = Task { await viewModel.sendMessage("One") }
        await wait { viewModel.streamingResponseText != nil }
        viewModel.stopGenerating()
        viewModel.stopGenerating()
        _ = await first.value
        #expect(recorder.announcements == [.stopped])

        let second = Task { await viewModel.sendMessage("Two") }
        await wait { viewModel.streamingResponseText != nil }
        viewModel.startNewChat()
        _ = await second.value
        #expect(recorder.announcements == [.stopped])
    }

    // MARK: - Following new text

    private typealias Position = ScrollFollowing.Position

    @Test("New text does not pull against a scroll in progress")
    func testScrollInProgress() {
        var following = ScrollFollowing()
        #expect(following.shouldScroll)
        following.isBeingScrolled = true
        #expect(!following.shouldScroll)
        following.isBeingScrolled = false
        #expect(following.shouldScroll, "A scroll that ends at the end goes on following")
    }

    @Test("New text is followed until the person scrolls up, and again at the end")
    func testFollowing() {
        var following = ScrollFollowing()
        let end = Position(visibleEnd: 1000, contentHeight: 1000, containerHeight: 500)
        let grown = Position(visibleEnd: 1000, contentHeight: 1400, containerHeight: 500)
        following.update(from: end, to: grown)
        #expect(following.isFollowing, "Arriving text is not scrolling")

        let scrolledUp = Position(visibleEnd: 900, contentHeight: 1400, containerHeight: 500)
        following.update(from: grown, to: scrolledUp)
        #expect(!following.isFollowing)

        let grownAgain = Position(visibleEnd: 900, contentHeight: 1800, containerHeight: 500)
        following.update(from: scrolledUp, to: grownAgain)
        let halfway = Position(visibleEnd: 1300, contentHeight: 1800, containerHeight: 500)
        following.update(from: grownAgain, to: halfway)
        #expect(!following.isFollowing, "Reading on is not the end yet")

        following.update(from: halfway, to: Position(visibleEnd: 1790, contentHeight: 1800, containerHeight: 500))
        #expect(following.isFollowing)
    }

    @Test("Scrolling up counts when text arrives in the same moment")
    func testScrollingUpWhileTextArrives() {
        var following = ScrollFollowing()
        following.isBeingScrolled = true
        following.update(
            from: Position(visibleEnd: 1000, contentHeight: 1000, containerHeight: 500),
            to: Position(visibleEnd: 900, contentHeight: 1100, containerHeight: 500)
        )
        following.isBeingScrolled = false
        #expect(!following.shouldScroll, "The person should stay where they scrolled to")
    }

    @Test("Touching the chat while text arrives does not stop following")
    func testTouchWhileTextArrives() {
        var following = ScrollFollowing()
        following.isBeingScrolled = true
        following.update(
            from: Position(visibleEnd: 1000, contentHeight: 1000, containerHeight: 500),
            to: Position(visibleEnd: 1000, contentHeight: 1200, containerHeight: 500)
        )
        following.isBeingScrolled = false
        #expect(following.shouldScroll)
    }

    @Test("One scroll up is enough while the keyboard is open")
    func testScrollingUpAboveTheKeyboard() {
        func position(offset: CGFloat, contentHeight: CGFloat = 2000) -> Position {
            Position(offset: offset, contentHeight: contentHeight, scrollViewHeight: 874, topInset: 116, bottomInset: 430)
        }
        let end = position(offset: 1556)
        #expect(end.isAtEnd)

        var following = ScrollFollowing()
        following.isBeingScrolled = true
        following.update(from: end, to: position(offset: 1386))
        following.isBeingScrolled = false
        #expect(!following.shouldScroll)

        following.update(from: position(offset: 1386), to: position(offset: 1386, contentHeight: 2180))
        #expect(!following.shouldScroll)
        following.update(from: position(offset: 1386, contentHeight: 2180), to: position(offset: 1736, contentHeight: 2180))
        #expect(following.shouldScroll, "Back at the end, new text is followed again")
    }

    @Test("The keyboard does not stop following, and sending a message resumes it")
    func testKeyboardAndSending() {
        var following = ScrollFollowing()
        let open = Position(visibleEnd: 700, contentHeight: 1000, containerHeight: 200)
        following.update(from: Position(visibleEnd: 1000, contentHeight: 1000, containerHeight: 500), to: open)
        #expect(following.isFollowing)

        following.update(from: open, to: Position(visibleEnd: 500, contentHeight: 1000, containerHeight: 200))
        #expect(!following.isFollowing)
        following.resume()
        #expect(following.isFollowing)
    }
}
