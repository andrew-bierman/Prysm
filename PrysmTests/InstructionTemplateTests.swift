//
//  InstructionTemplateTests.swift
//  PrysmTests
//

import Foundation
import Testing
@testable import Prysm

@MainActor
struct InstructionTemplateTests {
    @Test("InstructionTemplate.presets provides unique, non-empty shared templates")
    func testSharedPresetsAreValidAndUnique() throws {
        #expect(InstructionTemplate.presets.count == 6)
        #expect(instructionTemplates == InstructionTemplate.presets)

        var seenNames = Set<String>()
        var seenInstructions = Set<String>()
        for preset in InstructionTemplate.presets {
            #expect(!preset.name.isEmpty)
            #expect(!preset.icon.isEmpty)
            #expect(!preset.description.isEmpty)
            #expect(!preset.instructions.isEmpty)
            #expect(seenNames.insert(preset.name).inserted)
            #expect(seenInstructions.insert(preset.instructions).inserted)
        }

        let professional = try #require(InstructionTemplate.presets.first { $0.name == "Professional" })
        #expect(professional.instructions.contains("Please provide clear, professional responses"))
    }

    @Test("InstructionsDraft.matchingTemplate resolves trimmed presets and ignores custom text")
    func testMatchingTemplate() throws {
        let concise = try #require(InstructionTemplate.presets.first { $0.name == "Concise" })

        let exact = InstructionsDraft(useCustomInstructions: true, instructions: concise.instructions)
        #expect(exact.matchingTemplate == concise)

        let padded = InstructionsDraft(useCustomInstructions: true, instructions: "  \(concise.instructions)\n ")
        #expect(padded.matchingTemplate == concise)

        let custom = InstructionsDraft(useCustomInstructions: true, instructions: "Respond only in haiku.")
        #expect(custom.matchingTemplate == nil)

        let empty = InstructionsDraft(useCustomInstructions: true, instructions: "   ")
        #expect(empty.matchingTemplate == nil)
    }

    @Test("InstructionsDraft.budgetFillFraction scales proportionally and clamps safely")
    func testBudgetFillFraction() {
        let empty = InstructionsDraft(useCustomInstructions: true, instructions: "   ")
        #expect(empty.budgetFillFraction(in: 4096) == 0)

        let small = InstructionsDraft(useCustomInstructions: true, instructions: "Keep it brief.")
        #expect(small.budgetFillFraction(in: 0) == 0)
        #expect(small.budgetFillFraction(in: -100) == 0)
        let smallFraction = small.budgetFillFraction(in: 4096)
        #expect(smallFraction > 0 && smallFraction < 0.1)

        let huge = InstructionsDraft(useCustomInstructions: true, instructions: String(repeating: "word ", count: 2000))
        #expect(huge.budgetFillFraction(in: 1024) == 1.0)
    }
}
