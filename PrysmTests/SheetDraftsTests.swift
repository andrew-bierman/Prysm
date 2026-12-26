//
//  SheetDraftsTests.swift
//  PrysmTests
//

import Testing
@testable import Prysm

@MainActor
struct SheetDraftsTests {

    private let saved = InstructionsDraft(useCustomInstructions: true, instructions: "Saved")

    @Test("A rebuilt sheet resumes the unsaved instructions")
    func rebuiltSheetKeepsEdits() {
        let drafts = SheetDrafts()
        drafts.beginInstructions { saved }
        drafts.instructions.instructions = "Edited"

        drafts.beginInstructions { saved }

        #expect(drafts.instructions.instructions == "Edited")
    }

    @Test("Closing the sheet discards the edits")
    func closingDiscardsEdits() {
        let drafts = SheetDrafts()
        drafts.beginInstructions { saved }
        drafts.instructions.instructions = "Edited"
        drafts.endInstructions()

        drafts.beginInstructions { saved }

        #expect(drafts.instructions.instructions == "Saved")
    }
}
