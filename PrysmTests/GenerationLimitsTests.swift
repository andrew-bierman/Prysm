//
//  GenerationLimitsTests.swift
//  PrysmTests
//

import Testing
@testable import Prysm

@MainActor
struct GenerationLimitsTests {

    @Test("Settings saved by earlier versions are brought into range")
    func testClamping() {
        let limits = GenerationLimits(contextSize: 4096)

        #expect(limits.temperature(1.6) == 1.0)
        #expect(limits.temperature(-1) == 0)
        #expect(limits.temperature(0.7) == 0.7)
        #expect(limits.responseLength(8192) == 2048)
        #expect(limits.responseLength(0) == 256)
        #expect(limits.contextWindow(16384) == 4096)
        #expect(limits.contextWindow(2048) == 2048)
    }

    @Test("A larger context raises the maximums")
    func testLargerContext() {
        let limits = GenerationLimits(contextSize: 8192)

        #expect(limits.responseLengths == 256...4096)
        #expect(limits.contextWindows == 1024...8192)
        #expect(limits.temperatures == 0...1)
    }

    @Test("isAtDefaults detects default vs customized generation options under clamping")
    func testIsAtDefaults() {
        let limits = GenerationLimits(contextSize: 4096)
        #expect(limits.isAtDefaults(
            temperature: 0.7,
            maxTokens: 2048,
            streamResponses: true,
            autoSummarize: true,
            contextWindowSize: 4096
        ))
        #expect(!limits.isAtDefaults(
            temperature: 0.9,
            maxTokens: 2048,
            streamResponses: true,
            autoSummarize: true,
            contextWindowSize: 4096
        ))
        #expect(!limits.isAtDefaults(
            temperature: 0.7,
            maxTokens: 1024,
            streamResponses: true,
            autoSummarize: true,
            contextWindowSize: 4096
        ))
    }
}
