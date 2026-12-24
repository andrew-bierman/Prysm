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
    /// The view model the app launches with. Debug builds honour
    /// `ConversationSeed.launchArgument`; every other launch starts empty.
    static func makeForLaunch(arguments: [String] = ProcessInfo.processInfo.arguments) -> ChatViewModel {
#if DEBUG
        if ConversationSeed.isRequested(in: arguments) {
            return ChatViewModel(session: LanguageModelSession(transcript: ConversationSeed.transcript()))
        }
#endif
        return ChatViewModel()
    }
}
