//
//  Transcript+TokenCounting.swift
//  Prism
//
//  Based on Foundation-Models-Framework-Example
//

import Foundation
import FoundationModels

extension Transcript.Entry {
    var estimatedTokenCount: Int {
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
    var estimatedTokenCount: Int {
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
    var estimatedTokenCount: Int {
        return self.reduce(0) { $0 + $1.estimatedTokenCount }
    }
}

private func fastCharacterCount(_ text: String) -> Int {
    // Pure ASCII without CR guarantees 1 UTF-8 byte == 1 Character (avoiding CRLF grapheme merging).
    if let asciiCount = text.utf8.withContiguousStorageIfAvailable({ buffer -> Int? in
        for byte in buffer {
            if byte >= 0x80 || byte == 0x0D {
                return nil
            }
        }
        return buffer.count
    }) ?? nil {
        return asciiCount
    }
    return text.count
}

func estimateTokens(_ text: String) -> Int {
    guard !text.isEmpty else { return 0 }
    let characterCount = fastCharacterCount(text)
    let tokensPerChar = 1.0 / 4.5
    return max(1, Int(ceil(Double(characterCount) * tokensPerChar)))
}

func estimateTokensForStructured(_ content: GeneratedContent) -> Int {
    let jsonString = content.jsonString
    let characterCount = fastCharacterCount(jsonString)
    let tokensPerChar = 1.0 / 4.5
    return max(1, Int(ceil(Double(characterCount) * tokensPerChar)))
}

extension Transcript {
    var safeEstimatedTokenCount: Int {
        let baseTokens = estimatedTokenCount
        let buffer = Int(Double(baseTokens) * 0.25)
        let systemOverhead = 100
        return baseTokens + buffer + systemOverhead
    }

    func isApproachingLimit(threshold: Double = 0.70, maxTokens: Int = 4096) -> Bool {
        let currentTokens = safeEstimatedTokenCount
        let limitThreshold = Int(Double(maxTokens) * threshold)
        return currentTokens > limitThreshold
    }

    func entriesWithinTokenBudget(_ budget: Int) -> [Transcript.Entry] {
        var result: [Transcript.Entry] = []
        var tokenCount = 0

        if let instructions = self.first(where: {
            if case .instructions = $0 { return true }
            return false
        }) {
            result.append(instructions)
            tokenCount += instructions.estimatedTokenCount
        }

        var keptReversed: [Transcript.Entry] = []
        for entry in self.reversed() {
            if case .instructions = entry { continue }
            let entryTokens = entry.estimatedTokenCount
            if tokenCount + entryTokens > budget { break }

            keptReversed.append(entry)
            tokenCount += entryTokens
        }

        result.append(contentsOf: keptReversed.reversed())
        return result
    }
}