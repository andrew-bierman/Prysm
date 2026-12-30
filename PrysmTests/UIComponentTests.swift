//
//  UIComponentTests.swift
//  PrismTests
//
//  Testing UI components and design constants
//

import Testing
import Foundation
import Observation
import os
import SwiftUI
@testable import Prysm

@MainActor
struct UIComponentTests {

    @Test("Spacing constants have correct values")
    func testSpacingConstants() {
        #expect(Spacing.xSmall == 4)
        #expect(Spacing.small == 8)
        #expect(Spacing.medium == 12)
        #expect(Spacing.large == 16)
        #expect(Spacing.xLarge == 24)
        #expect(Spacing.xxLarge == 32)
    }

    @Test("Corner radius constants have correct values")
    func testCornerRadiusConstants() {
        #expect(CornerRadius.small == 8)
        #expect(CornerRadius.medium == 12)
        #expect(CornerRadius.large == 16)
        #expect(CornerRadius.xLarge == 20)
        #expect(CornerRadius.pill == 24)
    }

    @Test("Example types have correct properties")
    func testExampleTypes() {
        let examples: [ExampleType] = [.recipes, .bookRecommendations, .travelPlanning, .productReviews]

        for example in examples {
            #expect(!example.title.isEmpty)
            #expect(!example.subtitle.isEmpty)
            #expect(!example.icon.isEmpty)
            let _ = example.accentColor // Should not crash
        }
    }

    @Test("Language model info properties")
    func testLanguageModelInfo() {
        let model = LanguageModelInfo(
            id: "testModel",
            name: "Test Model",
            description: "A test language model",
            capabilities: ["Cap1", "Cap2", "Cap3"],
            icon: "brain",
            accentColor: .blue,
            isPro: false
        )

        #expect(model.id == "testModel")
        #expect(model.name == "Test Model")
        #expect(model.description == "A test language model")
        #expect(model.capabilities.count == 3)
        #expect(model.capabilities.contains("Cap1"))
        #expect(model.icon == "brain")
        #expect(model.accentColor == .blue)
        #expect(model.isPro == false)
    }
}

// MARK: - View Helper Tests

extension UIComponentTests {

    @Test("Example type color associations")
    func testExampleTypeColors() {
        // Each example type should return a valid Color
        let _ = ExampleType.recipes.accentColor
        let _ = ExampleType.bookRecommendations.accentColor
        let _ = ExampleType.travelPlanning.accentColor
        let _ = ExampleType.productReviews.accentColor
    }
}

// MARK: - NavigationCoordinator Tests

extension UIComponentTests {

    @Test("NavigationCoordinator updates selections and notifies @Observable observers")
    func testNavigationCoordinatorObservation() {
        let coordinator = NavigationCoordinator()
        coordinator.navigate(to: .chat)

        let didNotify = OSAllocatedUnfairLock(initialState: false)
        withObservationTracking {
            _ = coordinator.tabSelection
            _ = coordinator.splitViewSelection
        } onChange: {
            didNotify.withLock { $0 = true }
        }

        coordinator.navigate(to: .settings)

        #expect(coordinator.tabSelection == .settings)
        #expect(coordinator.splitViewSelection == .settings)
        #expect(didNotify.withLock { $0 })
    }
}

// MARK: - Markdown Rendering Tests

extension UIComponentTests {

    @Test("MarkdownRenderer parses inline formatting and preserves newlines")
    func testMarkdownInlineAndNewlines() {
        let input = "Line 1 **bold** and `code`\nLine 2 [link](https://example.com)"
        let blocks = MarkdownRenderer.parseBlocks(from: input)
        #expect(blocks == [.text(input)])

        let attributed = MarkdownRenderer.parseInlineAttributedString(input)
        let plain = String(attributed.characters)
        #expect(plain.contains("Line 1 bold and code\nLine 2 link"))
    }

    @Test("Links, and nothing else, are underlined")
    func testLinksAreUnderlined() {
        let attributed = MarkdownRenderer.parseInlineAttributedString("See [the site](https://example.com) or **ask**")
        let underlined = attributed.runs
            .filter { $0.swiftUI.underlineStyle != nil }
            .map { String(attributed[$0.range].characters) }

        #expect(underlined == ["the site"])
    }

    @Test("MarkdownRenderer extracts fenced code blocks and handles unclosed streaming fences")
    func testMarkdownFencedCodeBlocks() {
        let input = """
        Intro text
        ```swift
        let x = 1
        ```
        Outro text
        """
        let blocks = MarkdownRenderer.parseBlocks(from: input)
        #expect(blocks == [
            .text("Intro text"),
            .codeBlock(language: "swift", code: "let x = 1"),
            .text("Outro text")
        ])

        let streamingUnclosed = "Before\n```python\nprint(42)"
        let streamingBlocks = MarkdownRenderer.parseBlocks(from: streamingUnclosed)
        #expect(streamingBlocks == [
            .text("Before"),
            .codeBlock(language: "python", code: "print(42)")
        ])
    }

    @Test("MarkdownRenderer handles empty, malformed, and Unicode content safely")
    func testMarkdownEdgeCases() {
        #expect(MarkdownRenderer.parseBlocks(from: "").isEmpty)

        let malformed = "Unclosed **bold and [broken(link 🚀"
        let attributed = MarkdownRenderer.parseInlineAttributedString(malformed)
        #expect(String(attributed.characters) == malformed)
    }
}

// MARK: - Liquid Glass Surface Tests

extension UIComponentTests {

    @Test("PrysmGlassSurfaceModifier stores corner radius and interactivity")
    func testGlassSurfaceModifierConfiguration() {
        let nonInteractive = PrysmGlassSurfaceModifier(cornerRadius: CornerRadius.medium, isInteractive: false)
        #expect(nonInteractive.cornerRadius == CornerRadius.medium)
        #expect(nonInteractive.isInteractive == false)

        let interactive = PrysmGlassSurfaceModifier(cornerRadius: CornerRadius.pill, isInteractive: true)
        #expect(interactive.cornerRadius == CornerRadius.pill)
        #expect(interactive.isInteractive == true)

        _ = Text("Prompt").prysmGlassSurface(cornerRadius: CornerRadius.medium, interactive: true)
    }

    @Test("PrysmGlassContainer constructs with custom spacing")
    func testGlassContainerConfiguration() {
        let container = PrysmGlassContainer(spacing: Spacing.medium) {
            Text("Item 1")
            Text("Item 2")
        }
        #expect(container.spacing == Spacing.medium)
    }

    @Test("ChatTokenReadout adds live UTF-8 streaming tokens without double-counting committed responses")
    func testChatTokenReadoutStreamingAndCommitted() {
        #expect(ChatTokenReadout.estimatedStreamingTokens(for: nil) == 0)
        #expect(ChatTokenReadout.estimatedStreamingTokens(for: "") == 0)
        #expect(ChatTokenReadout.estimatedStreamingTokens(for: "Hi") == 1)
        #expect(ChatTokenReadout.estimatedStreamingTokens(for: "12345678") == 2)
        #expect(ChatTokenReadout.estimatedStreamingTokens(for: "🚀") == 1) // 4 UTF-8 bytes

        // Live streaming before response entry lands in transcript
        #expect(
            ChatTokenReadout.displayedTokenCount(
                transcriptTokens: 42,
                streamingResponseText: "123456789",
                lastEntryIsResponse: false
            ) == 45
        )

        // Once response entry lands in transcript, do not double-count streaming text
        #expect(
            ChatTokenReadout.displayedTokenCount(
                transcriptTokens: 45,
                streamingResponseText: "123456789",
                lastEntryIsResponse: true
            ) == 45
        )

        // Negative base counts clamp cleanly to 0
        #expect(
            ChatTokenReadout.displayedTokenCount(
                transcriptTokens: -5,
                streamingResponseText: nil,
                lastEntryIsResponse: false
            ) == 0
        )
    }

    @Test("LiveModelService.normalizedInstructions drops nil, empty, and whitespace-only instructions")
    func testNormalizedInstructions() {
        #expect(LiveModelService.normalizedInstructions(nil) == nil)
        #expect(LiveModelService.normalizedInstructions("") == nil)
        #expect(LiveModelService.normalizedInstructions("   \n\t  ") == nil)
        #expect(LiveModelService.normalizedInstructions("Answer concisely.") == "Answer concisely.")
        #expect(LiveModelService.normalizedInstructions("  Keep leading spaces  ") == "  Keep leading spaces  ")
    }
}
