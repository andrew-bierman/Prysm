//
//  FoundationModelsErrorTests.swift
//  PrysmTests
//

import Testing
import Foundation
import FoundationModels
@testable import Prysm

private struct MockTool: Tool {
    let name = "mock_tool"
    let description = "A mock tool for testing"

    func call(arguments: GeneratedContent) async throws -> String {
        return "ok"
    }
}

@MainActor
struct FoundationModelsErrorTests {

    @Test("FoundationModelsError provides expected localized descriptions")
    func testErrorDescriptions() {
        #expect(FoundationModelsError.sessionCreationFailed.errorDescription == "Failed to create language model session")
        #expect(FoundationModelsError.responseGenerationFailed("timeout").errorDescription == "Response generation failed: timeout")
        #expect(FoundationModelsError.toolCallFailed("search").errorDescription == "Tool call failed: search")
        #expect(FoundationModelsError.streamingFailed("interrupted").errorDescription == "Streaming failed: interrupted")
        #expect(FoundationModelsError.modelUnavailable("disabled").errorDescription == "Model unavailable: disabled")
    }

    @Test("FoundationModelsErrorHandler formats GenerationError cases")
    func testHandleGenerationErrors() {
        let context = LanguageModelSession.GenerationError.Context(debugDescription: "detail")

        let exceeded = FoundationModelsErrorHandler.handleGenerationError(.exceededContextWindowSize(context))
        #expect(exceeded == "Context window exceeded: detail")

        let unavailable = FoundationModelsErrorHandler.handleGenerationError(.assetsUnavailable(context))
        #expect(unavailable == "Model assets unavailable: detail")

        let guardrail = FoundationModelsErrorHandler.handleGenerationError(.guardrailViolation(context))
        #expect(guardrail.contains("safety guardrails"))

        let decoding = FoundationModelsErrorHandler.handleGenerationError(.decodingFailure(context))
        #expect(decoding == "Failed to decode response: detail")

        let guide = FoundationModelsErrorHandler.handleGenerationError(.unsupportedGuide(context))
        #expect(guide == "Unsupported generation guide: detail")

        let locale = FoundationModelsErrorHandler.handleGenerationError(.unsupportedLanguageOrLocale(context))
        #expect(locale == "Unsupported language/locale: detail")

        let rateLimited = FoundationModelsErrorHandler.handleGenerationError(.rateLimited(context))
        #expect(rateLimited == "Rate limited: detail")

        let concurrent = FoundationModelsErrorHandler.handleGenerationError(.concurrentRequests(context))
        #expect(concurrent == "Too many concurrent requests: detail")

        let refusal = FoundationModelsErrorHandler.handleGenerationError(
            .refusal(LanguageModelSession.GenerationError.Refusal(transcriptEntries: []), context)
        )
        #expect(refusal.contains("declined to respond"))
    }

    @Test("FoundationModelsErrorHandler formats ToolCallError")
    func testHandleToolCallError() {
        let error = LanguageModelSession.ToolCallError(
            tool: MockTool(),
            underlyingError: FoundationModelsError.toolCallFailed("boom")
        )
        let message = FoundationModelsErrorHandler.handleToolCallError(error)
        #expect(message == "Tool 'mock_tool' failed: Tool call failed: boom")
    }
}
