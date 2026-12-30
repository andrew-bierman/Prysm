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
    func testHandleGenerationErrors() throws {
        func message(for error: LanguageModelSession.GenerationError) throws -> String {
            let modelError = try #require(ModelError.mapping(error) as? ModelError)
            #expect(FoundationModelsErrorHandler.userMessage(for: error) == FoundationModelsErrorHandler.message(for: modelError))
            return FoundationModelsErrorHandler.message(for: modelError)
        }
        let context = LanguageModelSession.GenerationError.Context(debugDescription: "detail")

        let exceeded = try message(for: .exceededContextWindowSize(context))
        #expect(exceeded == "This conversation is too long for the model. Start a new chat or shorten the conversation.")

        let unavailable = try message(for: .assetsUnavailable(context))
        #expect(unavailable == FoundationModelsErrorHandler.modelNotReadyMessage)

        let guardrail = try message(for: .guardrailViolation(context))
        #expect(guardrail == "The model's built-in safety guardrails prevented this response. Try rephrasing your request or disable base system instructions in Settings.")

        let decoding = try message(for: .decodingFailure(context))
        #expect(decoding == "The model's response couldn't be read. Please try again.")

        let guide = try message(for: .unsupportedGuide(context))
        #expect(guide == "This request uses a feature the model doesn't support.")

        let locale = try message(for: .unsupportedLanguageOrLocale(context))
        #expect(locale == "The model doesn't support this language yet. Try again in a supported language.")

        let rateLimited = try message(for: .rateLimited(context))
        #expect(rateLimited == "Too many requests right now. Please wait a moment and try again.")

        let concurrent = try message(for: .concurrentRequests(context))
        #expect(concurrent == "The model is still answering a previous request. Please wait and try again.")

        let refusal = try message(for: 
            .refusal(LanguageModelSession.GenerationError.Refusal(transcriptEntries: []), context)
        )
        #expect(refusal == "The model declined to respond to this request. Try rephrasing or adjusting the system instructions in Settings.")

        for message in [exceeded, unavailable, guardrail, decoding, guide, locale, rateLimited, concurrent, refusal] {
            #expect(!message.contains("Domain="))
            #expect(!message.contains("Code="))
            #expect(!message.contains("UserInfo"))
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
        #expect(!assetMessage.contains("Code="))
        #expect(!assetMessage.contains("UserInfo"))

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

    @Test("Nested NSUnderlyingErrorKey chain is detected")
    func testSingleUnderlyingChain() {
        let inner = NSError(domain: "ModelManagerServices.ModelManagerError", code: 1026)
        let mid = NSError(domain: "Other.Mid", code: 2, userInfo: [NSUnderlyingErrorKey: inner])
        let outer = NSError(domain: "Other.Outer", code: 3, userInfo: [NSUnderlyingErrorKey: mid])
        #expect(FoundationModelsErrorHandler.isModelAssetFailure(outer))
        #expect(FoundationModelsErrorHandler.userMessage(for: outer) == FoundationModelsErrorHandler.modelNotReadyMessage)
    }

    @Test("Deep underlying chain stops at the depth cap")
    func testDepthCap() {
        let cap = FoundationModelsErrorHandler.maxUnderlyingErrorDepth
        func chain(extraLevels: Int) -> NSError {
            var error = NSError(domain: "ModelManagerServices.ModelManagerError", code: 1)
            for i in 0..<extraLevels {
                error = NSError(domain: "Other.Level\(i)", code: i, userInfo: [NSUnderlyingErrorKey: error])
            }
            return error
        }
        // Asset error exactly at the cap is found; one level deeper is not.
        #expect(FoundationModelsErrorHandler.isModelAssetFailure(chain(extraLevels: cap)))
        #expect(!FoundationModelsErrorHandler.isModelAssetFailure(chain(extraLevels: cap + 1)))
        #expect(!FoundationModelsErrorHandler.isModelAssetFailure(chain(extraLevels: 5_000)))
        #expect(FoundationModelsErrorHandler.userMessage(for: chain(extraLevels: 5_000)) == FoundationModelsErrorHandler.genericMessage)
    }

    @Test("Bridged GenerationError-domain errors are not reported as model-not-ready")
    func testBridgedGenerationErrorNotModelNotReady() {
        let domain = "FoundationModels.LanguageModelSession.GenerationError"
        let plain = NSError(domain: domain, code: 2)
        let nested = NSError(domain: "Other", code: 1, userInfo: [NSUnderlyingErrorKey: plain])
        let model = NSError(domain: "FoundationModels.SystemLanguageModel", code: 3)
        for error in [plain, nested, model] {
            #expect(!FoundationModelsErrorHandler.isModelAssetFailure(error))
            #expect(FoundationModelsErrorHandler.userMessage(for: error) == FoundationModelsErrorHandler.genericMessage)
        }
    }

    @Test("Detects UnifiedAssetFramework errors and classifies retryable vs non-retryable failures")
    func testRetryabilityAndAssetDomains() {
        let uaf = NSError(domain: "com.apple.UnifiedAssetFramework", code: 42)
        #expect(FoundationModelsErrorHandler.isModelAssetFailure(uaf))

        let context = LanguageModelSession.GenerationError.Context(debugDescription: "detail")
        #expect(FoundationModelsErrorHandler.isRetryable(LanguageModelSession.GenerationError.rateLimited(context)))
        #expect(FoundationModelsErrorHandler.isRetryable(LanguageModelSession.GenerationError.concurrentRequests(context)))
        #expect(FoundationModelsErrorHandler.isRetryable(LanguageModelSession.GenerationError.decodingFailure(context)))
        #expect(!FoundationModelsErrorHandler.isRetryable(LanguageModelSession.GenerationError.exceededContextWindowSize(context)))
        #expect(!FoundationModelsErrorHandler.isRetryable(LanguageModelSession.GenerationError.unsupportedLanguageOrLocale(context)))
        #expect(!FoundationModelsErrorHandler.isRetryable(FoundationModelsError.modelUnavailable("off")))
        #expect(FoundationModelsErrorHandler.isRetryable(FoundationModelsError.streamingFailed("drop")))
    }
}
