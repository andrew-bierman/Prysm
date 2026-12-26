//
//  GenerationLimits.swift
//  Prysm
//

import Foundation

/// The generation settings the model accepts.
///
/// Stored settings can be older than these limits, so they are clamped when
/// read as well as in the controls that change them.
struct GenerationLimits: Equatable {

    static let defaultContextWindow = 4096

    /// Tokens the model can hold, prompts and answers together.
    let contextSize: Int

    let temperatures = 0.0...1.0

    /// An answer may take up to half the context, which leaves room for the chat.
    var responseLengths: ClosedRange<Int> { 256...max(256, contextSize / 2) }

    var contextWindows: ClosedRange<Int> { 1024...max(1024, contextSize) }

    func temperature(_ value: Double) -> Double {
        value.clamped(to: temperatures)
    }

    func responseLength(_ value: Int) -> Int {
        value.clamped(to: responseLengths)
    }

    func contextWindow(_ value: Int) -> Int {
        value.clamped(to: contextWindows)
    }
}

private extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
