//
//  ExampleTypeTests.swift
//  PrysmTests
//

import Foundation
import Testing
@testable import Prysm

@MainActor
struct ExampleTypeTests {
    @Test("Every ExampleType provides non-empty metadata, placeholder, and at least two distinct starter prompts")
    func testExampleTypeMetadataAndSamplePrompts() {
        var allPrompts = Set<String>()

        for example in ExampleType.allCases {
            #expect(!example.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!example.subtitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!example.icon.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!example.placeholderText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(example.samplePrompts.count >= 2)

            let trimmed = example.samplePrompts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            #expect(trimmed.allSatisfy { !$0.isEmpty })
            #expect(Set(trimmed).count == trimmed.count)

            for prompt in trimmed {
                #expect(allPrompts.insert(prompt).inserted)
            }
        }
    }
}
