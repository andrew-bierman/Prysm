//
//  Transcript+TokenCounting.swift
//  Prism
//
//  Based on Foundation-Models-Framework-Example
//

import Foundation
import FoundationModels

extension Transcript.Entry {
    nonisolated var estimatedTokenCount: Int {
        switch self {
        case .instructions(let instructions):
            return instructions.segments.reduce(0) { $0 + $1.estimatedTokenCount }

        case .prompt(let prompt):
            return prompt.segments.reduce(0) { $0 + $1.estimatedTokenCount }

        case .response(let response):
            return response.segments.reduce(0) { $0 + $1.estimatedTokenCount }

        case .toolCalls(let toolCalls):
            return toolCalls.reduce(0) { total, call in
                total + estimateTokens(call.toolName) + 10
            }

        case .toolOutput(let output):
            return output.segments.reduce(0) { $0 + $1.estimatedTokenCount } + 3
        @unknown default:
            return 0 // Safe default for unknown cases
        }
    }
}

extension Transcript.Segment {
    nonisolated var estimatedTokenCount: Int {
        switch self {
        case .text(let textSegment):
            return estimateTokens(textSegment.content)

        case .structure(let structuredSegment):
            return estimateTokensForStructured(structuredSegment.content)
        @unknown default:
            return 0 // Safe default for unknown cases
        }
    }
}

extension Transcript {
    nonisolated var estimatedTokenCount: Int {
        self.reduce(0) { $0 + $1.estimatedTokenCount }
    }
}

nonisolated func fastCharacterCount(_ text: String) -> Int {
    // Under UAX #29, CRLF (0x0D followed by 0x0A) is the sole multi-byte extended grapheme cluster
    // within pure ASCII (0x00...0x7F), so pure-ASCII character count is `byteCount - crlfPairs`.
    if let asciiCount = text.utf8.withContiguousStorageIfAvailable({ buffer -> Int? in
        var crlfPairs = 0
        var prevWasCR = false
        for byte in buffer {
            if byte >= 0x80 {
                return nil
            }
            if prevWasCR && byte == 0x0A {
                crlfPairs += 1
            }
            prevWasCR = (byte == 0x0D)
        }
        return buffer.count - crlfPairs
    }) ?? nil {
        return asciiCount
    }
    return text.count
}

nonisolated func estimateTokens(_ text: String) -> Int {
    guard !text.isEmpty else { return 0 }
    let characterCount = fastCharacterCount(text)
    return max(1, Int(ceil(Double(characterCount) / 4.5)))
}

nonisolated func estimateTokensForStructured(_ content: GeneratedContent) -> Int {
    let jsonString = content.jsonString
    guard !jsonString.isEmpty else { return 0 }
    let characterCount = fastCharacterCount(jsonString)
    return max(1, Int(ceil(Double(characterCount) / 4.5)))
}

extension Transcript {
    nonisolated var safeEstimatedTokenCount: Int {
        let baseTokens = estimatedTokenCount
        let buffer = Int(Double(baseTokens) * 0.25)
        let systemOverhead = 100
        return baseTokens + buffer + systemOverhead
    }

    nonisolated func isApproachingLimit(threshold: Double = 0.70, maxTokens: Int = 4096) -> Bool {
        let currentTokens = safeEstimatedTokenCount
        let limitThreshold = Int(Double(maxTokens) * threshold)
        return currentTokens > limitThreshold
    }

    nonisolated func entriesWithinTokenBudget(_ budget: Int) -> [Transcript.Entry] {
        var firstInstructions: Transcript.Entry?
        var tokenCount = 0

        if let instructions = self.first(where: {
            if case .instructions = $0 { return true }
            return false
        }) {
            firstInstructions = instructions
            tokenCount += instructions.estimatedTokenCount
        }

        var keptReversed: [Transcript.Entry] = []
        keptReversed.reserveCapacity(self.count)
        for entry in self.reversed() {
            if case .instructions = entry { continue }
            let entryTokens = entry.estimatedTokenCount
            if tokenCount + entryTokens > budget { break }

            keptReversed.append(entry)
            tokenCount += entryTokens
        }

        var result: [Transcript.Entry] = []
        result.reserveCapacity(keptReversed.count + (firstInstructions == nil ? 0 : 1))
        if let firstInstructions {
            result.append(firstInstructions)
        }
        for idx in stride(from: keptReversed.count - 1, through: 0, by: -1) {
            result.append(keptReversed[idx])
        }
        return result
    }
}
