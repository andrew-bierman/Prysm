//
//  ConversationSeed.swift
//  Prysm
//
//  Launch-time conversation seeding for UI tests
//

import Foundation
import FoundationModels

#if DEBUG
/// A fixed conversation that UI tests can ask the app to start with.
///
/// The on-device model is unavailable on CI simulators, so no UI test can
/// produce a real response. Launching with `ConversationSeed.launchArgument`
/// starts the chat with this transcript instead, which makes every flow that
/// needs existing messages reachable end to end. Debug builds only.
enum ConversationSeed {

    /// Launch argument that requests the seeded conversation.
    static let launchArgument = "-uiTestSeedConversation"

    /// Launch argument that chooses where chats are saved: `memory` or `disk`.
    static let storeLaunchArgument = "-uiTestConversationStore"

    enum StoreRequest: String {
        /// Not saved at all.
        case memory
        /// Saved to a directory of its own, never with the user's chats.
        case disk
    }

    struct Exchange: Equatable {
        let prompt: String
        let response: String
    }

    static let exchanges = [
        Exchange(
            prompt: "What is Prysm?",
            response: "Prysm is a chat app that runs entirely on your device."
        ),
        Exchange(
            prompt: "Does it need an account?",
            response: "No account, API key or server is required."
        )
    ]

    static func isRequested(in arguments: [String] = ProcessInfo.processInfo.arguments) -> Bool {
        arguments.contains(launchArgument)
    }

    /// The requested store, or nil when the argument is absent. A missing or
    /// unknown value means `memory`, so a typo cannot touch the user's chats.
    static func storeRequest(in arguments: [String] = ProcessInfo.processInfo.arguments) -> StoreRequest? {
        guard let index = arguments.firstIndex(of: storeLaunchArgument) else { return nil }
        guard arguments.indices.contains(index + 1) else { return .memory }
        return StoreRequest(rawValue: arguments[index + 1]) ?? .memory
    }

    /// Launch argument that empties the `disk` store first.
    static let emptyStoreLaunchArgument = "-uiTestEmptyConversationStore"

    static let diskStore = ConversationStore(
        directory: URL.applicationSupportDirectory.appending(path: "UITestConversation", directoryHint: .isDirectory)
    )

    static func emptyDiskStore() {
        try? FileManager.default.removeItem(at: diskStore.directory)
    }

    static func transcript() -> Transcript {
        var entries: [Transcript.Entry] = []
        for (index, exchange) in exchanges.enumerated() {
            entries.append(.prompt(Transcript.Prompt(
                id: "seed-prompt-\(index)",
                segments: [.text(Transcript.TextSegment(content: exchange.prompt))]
            )))
            entries.append(.response(Transcript.Response(
                id: "seed-response-\(index)",
                assetIDs: [],
                segments: [.text(Transcript.TextSegment(content: exchange.response))]
            )))
        }
        return Transcript(entries: entries)
    }
}
#endif

extension ChatViewModel {
    /// The view model a window starts with. Debug builds honour
    /// `ConversationSeed.launchArgument`. Nothing is read from disk until the
    /// view calls `restoreSavedConversation()`.
    static func makeForLaunch(
        service: any ModelService,
        library: ChatLibrary,
        arguments: [String] = ProcessInfo.processInfo.arguments
    ) -> ChatViewModel {
#if DEBUG
        if ConversationSeed.isRequested(in: arguments) {
            return ChatViewModel(service: service, transcript: ConversationSeed.transcript(), library: library)
        }
#endif
        return ChatViewModel(service: service, library: library)
    }
}
