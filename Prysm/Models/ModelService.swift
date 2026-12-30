//
//  ModelService.swift
//  Prysm
//
//  The only code that talks to Apple's on-device model
//

import Foundation
import FoundationModels
import os

/// Everything the app needs from a language model.
///
/// The app makes one service at launch and passes it down, so every screen
/// agrees on whether the model is available and what it can do.
protocol ModelService: AnyObject {
    var availability: SystemLanguageModel.Availability { get }

    /// How many tokens one session can hold, prompts and answers together.
    var contextSize: Int { get }

    /// An empty chat. Empty instructions mean none.
    func makeSession(instructions: String) -> any ModelSession

    /// A session that continues from `transcript`.
    func makeSession(transcript: Transcript) -> any ModelSession

    /// One structured answer, outside any chat.
    func generate<Content: Generable & Sendable>(
        _ type: Content.Type,
        from prompt: String,
        instructions: String?
    ) async throws -> Content
}

/// One conversation with the model.
///
/// Conforming types must be observable, or the chat would not update when the
/// transcript grows.
protocol ModelSession: AnyObject {
    var transcript: Transcript { get }

    /// Calls `onPartial` with all the text so far each time more arrives.
    func streamResponse(
        to prompt: String,
        options: GenerationOptions,
        onPartial: (String) -> Void
    ) async throws

    func respond(to prompt: String, options: GenerationOptions) async throws -> String

    func rate(_ sentiment: LanguageModelFeedback.Sentiment)
}

/// Why the model could not answer, independent of the framework's own types.
nonisolated enum ModelError: Error, Equatable, Sendable {
    case contextWindowExceeded
    case assetsUnavailable
    case guardrailViolation
    case decodingFailure
    case unsupportedGuide
    case unsupportedLanguage
    case rateLimited
    case concurrentRequests
    case refusal

    /// Nil for a case added in a later OS version.
    init?(_ error: LanguageModelSession.GenerationError) {
        switch error {
        case .exceededContextWindowSize:
            self = .contextWindowExceeded
        case .assetsUnavailable:
            self = .assetsUnavailable
        case .guardrailViolation:
            self = .guardrailViolation
        case .decodingFailure:
            self = .decodingFailure
        case .unsupportedGuide:
            self = .unsupportedGuide
        case .unsupportedLanguageOrLocale:
            self = .unsupportedLanguage
        case .rateLimited:
            self = .rateLimited
        case .concurrentRequests:
            self = .concurrentRequests
        case .refusal:
            self = .refusal
        @unknown default:
            return nil
        }
    }

    /// The matching case for a framework error; any other error unchanged.
    static func mapping(_ error: any Error) -> any Error {
        guard let generationError = error as? LanguageModelSession.GenerationError,
              let modelError = ModelError(generationError) else { return error }
        return modelError
    }
}

/// Apple's on-device model.
final class LiveModelService: ModelService {

    /// Used while the model is unavailable and cannot report its own size.
    static let fallbackContextSize = 4096

    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Prysm", category: "ModelService")

    /// The app's own error for a framework error, whose details are logged
    /// here because the app's error does not carry them.
    fileprivate static func reported(_ error: any Error) -> any Error {
        let mapped = ModelError.mapping(error)
        if mapped is ModelError {
            // Can include transcript entries or model output, so keep it private.
            logger.error("Model error detail: \(String(reflecting: error), privacy: .private)")
        }
        return mapped
    }

    private var model: SystemLanguageModel { SystemLanguageModel.default }

    var availability: SystemLanguageModel.Availability {
        model.availability
    }

    var contextSize: Int {
        guard case .available = model.availability else { return Self.fallbackContextSize }
        return model.contextSize
    }

    /// Returns `instructions` when it contains non-whitespace characters, or `nil` when empty/blank.
    nonisolated static func normalizedInstructions(_ instructions: String?) -> String? {
        guard let instructions, !instructions.isEmpty else { return nil }
        for byte in instructions.utf8 {
            if byte >= 0x80 {
                return instructions.contains(where: { !$0.isWhitespace }) ? instructions : nil
            }
            if byte != 0x20 && !(byte >= 0x09 && byte <= 0x0D) {
                return instructions
            }
        }
        return nil
    }

    func makeSession(instructions: String) -> any ModelSession {
        if let activeInstructions = Self.normalizedInstructions(instructions) {
            return LiveModelSession(LanguageModelSession(instructions: Instructions(activeInstructions)))
        }
        return LiveModelSession(LanguageModelSession())
    }

    func makeSession(transcript: Transcript) -> any ModelSession {
        LiveModelSession(LanguageModelSession(transcript: transcript))
    }

    func generate<Content: Generable & Sendable>(
        _ type: Content.Type,
        from prompt: String,
        instructions: String?
    ) async throws -> Content {
        let session = Self.normalizedInstructions(instructions)
            .map { LanguageModelSession(instructions: Instructions($0)) } ?? LanguageModelSession()
        do {
            return try await session.respond(to: Prompt(prompt), generating: type).content
        } catch {
            throw LiveModelService.reported(error)
        }
    }
}

/// Reads through to `LanguageModelSession`, which is observable itself.
private final class LiveModelSession: ModelSession {
    private let session: LanguageModelSession

    init(_ session: LanguageModelSession) {
        self.session = session
    }

    var transcript: Transcript { session.transcript }

    func streamResponse(
        to prompt: String,
        options: GenerationOptions,
        onPartial: (String) -> Void
    ) async throws {
        do {
            for try await partial in session.streamResponse(to: Prompt(prompt), options: options) {
                onPartial(partial.content)
            }
        } catch {
            throw LiveModelService.reported(error)
        }
    }

    func respond(to prompt: String, options: GenerationOptions) async throws -> String {
        do {
            return try await session.respond(to: Prompt(prompt), options: options).content
        } catch {
            throw LiveModelService.reported(error)
        }
    }

    func rate(_ sentiment: LanguageModelFeedback.Sentiment) {
        _ = session.logFeedbackAttachment(sentiment: sentiment)
    }
}

enum ModelServiceFactory {
    /// The service the app launches with. Debug builds honour
    /// `ScriptedModelService.launchArgument`; every other launch uses Apple's model.
    static func makeForLaunch(arguments: [String] = ProcessInfo.processInfo.arguments) -> any ModelService {
#if DEBUG
        if let script = ScriptedModelService.script(in: arguments) {
            return ScriptedModelService(script, chunkDelay: ScriptedModelService.uiTestChunkDelay)
        }
#endif
        return LiveModelService()
    }
}
