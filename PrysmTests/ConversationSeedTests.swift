//
//  ConversationSeedTests.swift
//  PrysmTests
//
//  Testing the launch-time conversation seed used by UI tests
//

import Testing
import Foundation
import FoundationModels
@testable import Prysm

// ConversationSeed only exists in Debug builds.
#if DEBUG
@MainActor
struct ConversationSeedTests {

    @Test("Seed is only requested by its launch argument")
    func testSeedRequestedOnlyByLaunchArgument() {
        #expect(ConversationSeed.isRequested(in: ["Prysm", ConversationSeed.launchArgument, "YES"]))
        #expect(!ConversationSeed.isRequested(in: ["Prysm", "-hasSeenWelcome", "YES"]))
        #expect(!ConversationSeed.isRequested(in: []))
    }

    @Test("Seed transcript alternates prompts and responses")
    func testSeedTranscriptAlternatesPromptsAndResponses() {
        let entries = Array(ConversationSeed.transcript())

        #expect(entries.count == ConversationSeed.exchanges.count * 2)
        for (index, entry) in entries.enumerated() {
            switch entry {
            case .prompt:
                #expect(index.isMultiple(of: 2))
            case .response:
                #expect(!index.isMultiple(of: 2))
            default:
                Issue.record("Seed transcript should only contain prompts and responses")
            }
        }
        #expect(Set(entries.map(\.id)).count == entries.count)
    }

    @Test("Launching with the seed argument starts with the seeded conversation")
    func testLaunchWithSeedArgumentHasConversation() {
        let viewModel = ChatViewModel.makeForLaunch(arguments: ["Prysm", ConversationSeed.launchArgument, "YES"])

        #expect(viewModel.hasConversationHistory)
        #expect(viewModel.displayedEntries.count == ConversationSeed.exchanges.count * 2)

        let export = viewModel.formattedTranscriptForExport()
        for exchange in ConversationSeed.exchanges {
            #expect(export.contains("User: \(exchange.prompt)"))
            #expect(export.contains("Assistant: \(exchange.response)"))
        }
    }

    @Test("Launching without the seed argument starts empty")
    func testLaunchWithoutSeedArgumentIsEmpty() {
        let viewModel = ChatViewModel.makeForLaunch(arguments: ["Prysm"])

        #expect(!viewModel.hasConversationHistory)
        #expect(viewModel.formattedTranscriptForExport().isEmpty)
    }

    @Test("Clearing a seeded conversation empties it")
    func testClearChatEmptiesSeededConversation() {
        let viewModel = ChatViewModel.makeForLaunch(arguments: [ConversationSeed.launchArgument])

        viewModel.clearChat()

        #expect(!viewModel.hasConversationHistory)
    }
}
#endif
