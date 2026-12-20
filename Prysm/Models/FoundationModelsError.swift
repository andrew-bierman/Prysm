//
//  FoundationModelsError.swift
//  Prism
//
//  Based on Foundation-Models-Framework-Example
//

import Foundation
import FoundationModels
import os

nonisolated enum FoundationModelsError: LocalizedError, Sendable {
    case sessionCreationFailed
    case responseGenerationFailed(String)
    case toolCallFailed(String)
    case streamingFailed(String)
    case modelUnavailable(String)

    var errorDescription: String? {
        switch self {
        case .sessionCreationFailed:
            return "Failed to create language model session"
        case .responseGenerationFailed(let message):
            return "Response generation failed: \(message)"
        case .toolCallFailed(let message):
            return "Tool call failed: \(message)"
        case .streamingFailed(let message):
            return "Streaming failed: \(message)"
        case .modelUnavailable(let message):
            return "Model unavailable: \(message)"
        }
    }
}

struct FoundationModelsErrorHandler: Sendable {
    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Prysm", category: "FoundationModels")

    static let genericMessage = "Something went wrong while generating a response. Please try again."
    static let modelNotReadyMessage = "The on-device model isn't ready yet. Make sure Apple Intelligence is enabled and finished downloading in Settings, then try again."

    /// Single entry point for turning any error into a short, user-facing message.
    /// Only the error type, domain and code are logged publicly; the full error is private and never shown.
    static func userMessage(for error: Error) -> String {
        let nsError = error as NSError
        logger.error("Generation failed: \(String(describing: type(of: error)), privacy: .public) domain=\(nsError.domain, privacy: .public) code=\(nsError.code, privacy: .public)")
        // Full reflection can include transcript entries or model output, so keep it private.
        logger.error("Generation failure detail: \(String(reflecting: error), privacy: .private)")
        if let generationError = error as? LanguageModelSession.GenerationError {
            return handleGenerationError(generationError)
        } else if let toolCallError = error as? LanguageModelSession.ToolCallError {
            return handleToolCallError(toolCallError)
        } else if let customError = error as? FoundationModelsError {
            return customError.localizedDescription
        } else if isModelAssetFailure(error) {
            return modelNotReadyMessage
        }
        return genericMessage
    }

    /// Maximum depth when walking nested underlying errors.
    static let maxUnderlyingErrorDepth = 8

    /// Detects bridged NSErrors from the model asset stack (ModelManagerServices,
    /// SensitiveContentAnalysisML) that don't cast to the Swift type, e.g. when the
    /// on-device model or its safety assets are missing. Bridged GenerationError or
    /// SystemLanguageModel domains are deliberately not matched: they also carry
    /// guardrail, rate-limit and context-window failures.
    static func isModelAssetFailure(_ error: Error) -> Bool {
        let markers = ["ModelManager", "SensitiveContentAnalysis"]
        func matches(_ ns: NSError, depth: Int) -> Bool {
            if markers.contains(where: { ns.domain.contains($0) }) { return true }
            guard depth < maxUnderlyingErrorDepth else { return false }
            let nested = (ns.userInfo[NSMultipleUnderlyingErrorsKey] as? [NSError]) ?? []
            let single = (ns.userInfo[NSUnderlyingErrorKey] as? NSError).map { [$0] } ?? []
            return (nested + single).contains(where: { matches($0, depth: depth + 1) })
        }
        return matches(error as NSError, depth: 0)
    }

    static func handleGenerationError(_ error: LanguageModelSession.GenerationError) -> String {
        switch error {
        case .exceededContextWindowSize:
            return "This conversation is too long for the model. Start a new chat or shorten the conversation."
        case .assetsUnavailable:
            return modelNotReadyMessage
        case .guardrailViolation:
            return "The model's built-in safety guardrails prevented this response. Try rephrasing your request or disable base system instructions in Settings."
        case .decodingFailure:
            return "The model's response couldn't be read. Please try again."
        case .unsupportedGuide:
            return "This request uses a feature the model doesn't support."
        case .unsupportedLanguageOrLocale:
            return "The model doesn't support this language yet. Try again in a supported language."
        case .rateLimited:
            return "Too many requests right now. Please wait a moment and try again."
        case .concurrentRequests:
            return "The model is still answering a previous request. Please wait and try again."
        case .refusal:
            return "The model declined to respond to this request. Try rephrasing or adjusting the system instructions in Settings."
        @unknown default:
            return genericMessage
        }
    }

    static func handleToolCallError(_ error: LanguageModelSession.ToolCallError) -> String {
        return "The tool '\(error.tool.name)' couldn't complete. Please try again."
    }
}
