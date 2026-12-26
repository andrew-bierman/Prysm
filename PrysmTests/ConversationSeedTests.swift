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
        let viewModel = ChatViewModel.makeForLaunch(service: LiveModelService(), library: ChatLibrary(), arguments: ["Prysm", ConversationSeed.launchArgument, "YES"])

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
        let viewModel = ChatViewModel.makeForLaunch(service: LiveModelService(), library: ChatLibrary(), arguments: ["Prysm"])

        #expect(!viewModel.hasConversationHistory)
        #expect(viewModel.formattedTranscriptForExport().isEmpty)
    }

    @Test("Clearing a seeded conversation empties it")
    func testClearChatEmptiesSeededConversation() {
        let viewModel = ChatViewModel.makeForLaunch(service: LiveModelService(), library: ChatLibrary(), arguments: [ConversationSeed.launchArgument])

        viewModel.deleteChat(viewModel.chatID)

        #expect(!viewModel.hasConversationHistory)
    }

    // MARK: - Conversation store

    private let seedArguments = ["Prysm", ConversationSeed.launchArgument, "YES"]
    private let diskArguments = ["Prysm", ConversationSeed.storeLaunchArgument, "disk"]
    private let memoryArguments = ["Prysm", ConversationSeed.storeLaunchArgument, "memory"]

    /// Launches and restores as the app and its root view do.
    private func launch(_ arguments: [String]) -> ChatViewModel {
        let viewModel = ChatViewModel.makeForLaunch(
            service: LiveModelService(),
            library: ChatLibrary.makeForLaunch(arguments: arguments),
            arguments: arguments
        )
        viewModel.restoreSavedConversation()
        return viewModel
    }

    @Test("The store argument is parsed and never falls back to the user's chat")
    func testStoreRequestParsing() {
        let argument = ConversationSeed.storeLaunchArgument
        // UI tests pass this exact string from another process.
        #expect(argument == "-uiTestConversationStore")

        #expect(ConversationSeed.storeRequest(in: ["Prysm", argument, "disk"]) == .disk)
        #expect(ConversationSeed.storeRequest(in: ["Prysm", argument, "memory"]) == .memory)
        #expect(ConversationSeed.storeRequest(in: ["Prysm", argument, "dsik"]) == .memory)
        #expect(ConversationSeed.storeRequest(in: ["Prysm", argument]) == .memory)
        #expect(ConversationSeed.storeRequest(in: seedArguments) == nil)
        #expect(ConversationSeed.storeRequest(in: []) == nil)
    }

    @Test("The UI test store never uses the user's directory")
    func testDiskStoreIsSeparateFromSharedStore() {
        #expect(ConversationSeed.diskStore.directory.lastPathComponent == "UITestConversation")
        // UI tests pass this exact string from another process.
        #expect(ConversationSeed.emptyStoreLaunchArgument == "-uiTestEmptyConversationStore")
    }

    // The next test is the only one that writes the UI test directory. It never
    // suspends, so tests running in parallel cannot see that directory change.
    @Test("A disk launch keeps the seeded chat for the next launch and a memory launch does not")
    func testDiskAndMemoryLaunches() {
        let store = ConversationSeed.diskStore
        ConversationSeed.emptyDiskStore()
        defer { ConversationSeed.emptyDiskStore() }
        let seedIDs = ConversationSeed.transcript().map(\.id)

        // Nothing is saved without a disk store.
        #expect(launch(seedArguments + memoryArguments.dropFirst()).displayedEntries.map(\.id) == seedIDs)
        #expect(launch(seedArguments).displayedEntries.map(\.id) == seedIDs)
        #expect(store.loadAllChats().isEmpty)
        #expect(!launch(diskArguments).hasConversationHistory)

        // Building the view model does no file access; restoring does.
        let arguments = seedArguments + diskArguments.dropFirst()
        let seeded = ChatViewModel.makeForLaunch(
            service: LiveModelService(),
            library: ChatLibrary.makeForLaunch(arguments: arguments),
            arguments: arguments
        )
        #expect(store.loadAllChats().isEmpty)
        seeded.restoreSavedConversation()
        #expect(store.loadAllChats().first?.messages.map(\.id) == seedIDs)

        let relaunched = launch(diskArguments)
        #expect(relaunched.displayedEntries.map(\.id) == seedIDs)
        #expect(!launch(memoryArguments).hasConversationHistory)

        relaunched.deleteChat(relaunched.chatID)
        #expect(!launch(diskArguments).hasConversationHistory)

        launch(arguments).persistConversation()
        #expect(store.loadAllChats().count == 1)
        #expect(!launch(diskArguments + [ConversationSeed.emptyStoreLaunchArgument]).hasConversationHistory)
        #expect(store.loadAllChats().isEmpty)
    }
}
#endif
