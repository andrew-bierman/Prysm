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

    @Test("Tracks unsaved instructions changes and resets example prompt cleanly")
    func tracksDirtyStateAndExampleReset() {
        let drafts = SheetDrafts()
        #expect(!drafts.hasUnsavedInstructionsChanges)

        drafts.beginInstructions { saved }
        #expect(!drafts.hasUnsavedInstructionsChanges)

        drafts.instructions.instructions = "Edited"
        #expect(drafts.hasUnsavedInstructionsChanges)

        drafts.instructions = saved
        #expect(!drafts.hasUnsavedInstructionsChanges)

        drafts.endInstructions()
        #expect(!drafts.hasUnsavedInstructionsChanges)

        drafts.examplePrompt = "Draft prompt"
        drafts.resetExamplePrompt()
        #expect(drafts.examplePrompt.isEmpty)
    }
}
