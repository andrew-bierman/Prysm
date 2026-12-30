//
//  GenerationLimits.swift
//  Prysm
//

import Foundation

/// The generation settings the model accepts.
///
/// Stored settings can be older than these limits, so they are clamped when
/// read as well as in the controls that change them.
nonisolated struct GenerationLimits: Equatable, Sendable {

    static let defaultTemperature = 0.7
    static let defaultResponseLength = 2048
    static let defaultStreamResponses = true
    static let defaultAutoSummarize = true
    static let defaultContextWindow = 4096

    /// Tokens the model can hold, prompts and answers together.
    let contextSize: Int

    let temperatures = 0.0...1.0

    /// An answer may take up to half the context, which leaves room for the chat.
    var responseLengths: ClosedRange<Int> { 256...max(256, contextSize / 2) }

    var contextWindows: ClosedRange<Int> { 1024...max(1024, contextSize) }

    func temperature(_ value: Double) -> Double {
        guard value.isFinite else { return Self.defaultTemperature }
        return value.clamped(to: temperatures)
    }

    func responseLength(_ value: Int) -> Int {
        value.clamped(to: responseLengths)
    }

    func contextWindow(_ value: Int) -> Int {
        value.clamped(to: contextWindows)
    }

    /// Whether the given options already match the clamped default values for this model's context size.
    func isAtDefaults(
        temperature: Double,
        maxTokens: Int,
        streamResponses: Bool,
        autoSummarize: Bool,
        contextWindowSize: Int
    ) -> Bool {
        abs(self.temperature(temperature) - self.temperature(Self.defaultTemperature)) < 0.0001
            && responseLength(maxTokens) == responseLength(Self.defaultResponseLength)
            && streamResponses == Self.defaultStreamResponses
            && autoSummarize == Self.defaultAutoSummarize
            && contextWindow(contextWindowSize) == contextWindow(Self.defaultContextWindow)
    }
}

private nonisolated extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
