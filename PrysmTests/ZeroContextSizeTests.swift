//
//  ZeroContextSizeTests.swift
//  PrysmTests
//

import SwiftUI
import Testing
@testable import Prysm

/// A model can report itself available with a context size of 0 (seen on the
/// iOS 27.3 Simulator). A slider whose range is narrower than its step traps.
@MainActor
struct ZeroContextSizeTests {

    @Test("Every reported context size leaves room for one slider step", arguments: [0, -1, 1, 256, 600, 1024, 4096])
    func testRangesFitTheirSteps(contextSize: Int) {
        let limits = GenerationLimits(contextSize: contextSize)

        #expect(limits.responseLengths.upperBound - limits.responseLengths.lowerBound >= 256)
        #expect(limits.contextWindows.upperBound >= limits.contextWindows.lowerBound)
    }

    @Test("An unreported context size uses the default window")
    func testUnreportedSize() {
        #expect(GenerationLimits(contextSize: 0) == GenerationLimits(contextSize: 4096))
    }

    @Test("Generation Options lays out when the model reports no context size")
    func testViewLaysOut() {
        let view = GenerationOptionsView(limits: GenerationLimits(contextSize: 0))
#if os(macOS)
        let host = NSHostingView(rootView: view)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 500, height: 900),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        window.close()
#else
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
        window.rootViewController = UIHostingController(rootView: view)
        window.isHidden = false
        window.layoutIfNeeded()
        window.isHidden = true
#endif
    }
}
