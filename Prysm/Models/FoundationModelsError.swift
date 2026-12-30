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

    nonisolated static let genericMessage = "Something went wrong while generating a response. Please try again."
    static let modelNotReadyMessage = ModelUnavailabilityReason.missingModelText

    static func userMessage(for error: Error) -> String {
        let nsError = error as NSError
        logger.error("Generation failed: \(String(describing: type(of: error)), privacy: .public) domain=\(nsError.domain, privacy: .public) code=\(nsError.code, privacy: .public)")
        // Full reflection can include transcript entries or model output, so keep it private.
        logger.error("Generation failure detail: \(String(reflecting: error), privacy: .private)")
        if let modelError = ModelError.mapping(error) as? ModelError {
            return message(for: modelError)
        } else if let toolCallError = error as? LanguageModelSession.ToolCallError {
            return handleToolCallError(toolCallError)
        } else if let customError = error as? FoundationModelsError {
            return customError.localizedDescription
        } else if isModelAssetFailure(error) {
            return modelNotReadyMessage
        }
        return genericMessage
    }

    nonisolated static let maxUnderlyingErrorDepth = 8
    private nonisolated static let assetDomainMarkers = [
        "ModelManager",
        "SensitiveContentAnalysis",
        "UnifiedAssetFramework"
    ]

    nonisolated static func isModelAssetFailure(_ error: Error) -> Bool {
        let root = error as NSError
        if assetDomainMarkers.contains(where: { root.domain.contains($0) }) { return true }
        let rootChildren = root.underlyingErrors
        guard !rootChildren.isEmpty else { return false }

        var visited: Set<ObjectIdentifier> = [ObjectIdentifier(root)]
        func matches(_ ns: NSError, depth: Int) -> Bool {
            guard visited.insert(ObjectIdentifier(ns)).inserted else { return false }
            if assetDomainMarkers.contains(where: { ns.domain.contains($0) }) { return true }
            guard depth < maxUnderlyingErrorDepth else { return false }
            return ns.underlyingErrors.contains(where: { matches($0 as NSError, depth: depth + 1) })
        }
        return rootChildren.contains(where: { matches($0 as NSError, depth: 1) })
    }

    /// Whether retrying the same prompt without changing input or device configuration can succeed.
    nonisolated static func isRetryable(_ error: Error) -> Bool {
        if let modelError = ModelError.mapping(error) as? ModelError {
            switch modelError {
            case .rateLimited, .concurrentRequests, .decodingFailure, .assetsUnavailable:
                return true
            case .contextWindowExceeded, .guardrailViolation, .unsupportedGuide, .unsupportedLanguage, .refusal:
                return false
            }
        }
        if error is LanguageModelSession.ToolCallError {
            return true
        }
        if let customError = error as? FoundationModelsError {
            switch customError {
            case .responseGenerationFailed, .toolCallFailed, .streamingFailed, .sessionCreationFailed:
                return true
            case .modelUnavailable:
                return false
            }
        }
        return true
    }

    static func message(for error: ModelError) -> String {
        switch error {
        case .contextWindowExceeded:
            return "This conversation is too long for the model. Start a new chat or shorten the conversation."
        case .assetsUnavailable:
            return modelNotReadyMessage
        case .guardrailViolation:
            return "The model's built-in safety guardrails prevented this response. Try rephrasing your request or disable base system instructions in Settings."
        case .decodingFailure:
            return "The model's response couldn't be read. Please try again."
        case .unsupportedGuide:
            return "This request uses a feature the model doesn't support."
        case .unsupportedLanguage:
            return "The model doesn't support this language yet. Try again in a supported language."
        case .rateLimited:
            return "Too many requests right now. Please wait a moment and try again."
        case .concurrentRequests:
            return "The model is still answering a previous request. Please wait and try again."
        case .refusal:
            return "The model declined to respond to this request. Try rephrasing or adjusting the system instructions in Settings."
        }
    }

    nonisolated static func handleToolCallError(_ error: LanguageModelSession.ToolCallError) -> String {
        return "The tool '\(error.tool.name)' couldn't complete. Please try again."
    }
}
