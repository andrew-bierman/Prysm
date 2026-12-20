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
        #expect(exceeded.contains("too long"))

        let unavailable = FoundationModelsErrorHandler.handleGenerationError(.assetsUnavailable(context))
        #expect(unavailable == FoundationModelsErrorHandler.modelNotReadyMessage)

        let guardrail = FoundationModelsErrorHandler.handleGenerationError(.guardrailViolation(context))
        #expect(guardrail.contains("safety guardrails"))

        let decoding = FoundationModelsErrorHandler.handleGenerationError(.decodingFailure(context))
        #expect(decoding.contains("couldn't be read"))

        let guide = FoundationModelsErrorHandler.handleGenerationError(.unsupportedGuide(context))
        #expect(guide.contains("doesn't support"))

        let locale = FoundationModelsErrorHandler.handleGenerationError(.unsupportedLanguageOrLocale(context))
        #expect(locale.contains("language"))

        let rateLimited = FoundationModelsErrorHandler.handleGenerationError(.rateLimited(context))
        #expect(rateLimited.contains("Too many requests"))

        let concurrent = FoundationModelsErrorHandler.handleGenerationError(.concurrentRequests(context))
        #expect(concurrent.contains("previous request"))

        let refusal = FoundationModelsErrorHandler.handleGenerationError(
            .refusal(LanguageModelSession.GenerationError.Refusal(transcriptEntries: []), context)
        )
        #expect(refusal.contains("declined to respond"))

        for message in [exceeded, unavailable, guardrail, decoding, guide, locale, rateLimited, concurrent, refusal] {
            #expect(!message.contains("detail"))
        }
    }

    @Test("userMessage never leaks raw NSError dumps")
    func testUserMessageHidesRawErrors() {
        let inner = NSError(domain: "ModelManagerServices.ModelManagerError", code: 1026)
        let mid = NSError(domain: "com.apple.SensitiveContentAnalysisML", code: 15,
                          userInfo: [NSMultipleUnderlyingErrorsKey: [inner]])
        let outer = NSError(domain: "FoundationModels.LanguageModelSession.GenerationError", code: -1,
                            userInfo: [NSMultipleUnderlyingErrorsKey: [mid]])
        let assetMessage = FoundationModelsErrorHandler.userMessage(for: outer)
        #expect(assetMessage == FoundationModelsErrorHandler.modelNotReadyMessage)
        #expect(!assetMessage.contains("Domain="))

        let unknown = FoundationModelsErrorHandler.userMessage(for: NSError(domain: "Other", code: 7))
        #expect(unknown == FoundationModelsErrorHandler.genericMessage)
    }

    @Test("FoundationModelsErrorHandler formats ToolCallError")
    func testHandleToolCallError() {
        let error = LanguageModelSession.ToolCallError(
            tool: MockTool(),
            underlyingError: FoundationModelsError.toolCallFailed("boom")
        )
        let message = FoundationModelsErrorHandler.handleToolCallError(error)
        #expect(message == "The tool 'mock_tool' couldn't complete. Please try again.")
    }
}
