//
//  ErrorHandlerAndAppearanceTests.swift
//  PrysmTests
//

import Foundation
import FoundationModels
import SwiftUI
import Testing
@testable import Prysm

@Suite("Nonisolated error handler, appearance settings, and layout constants")
struct ErrorHandlerAndAppearanceTests {

    @Test("FoundationModelsErrorHandler fast paths and retry classification work off the main actor")
    nonisolated func testErrorHandlerNonisolatedFastPaths() {
        let plain = NSError(domain: "com.example.unrelated", code: 1)
        #expect(!FoundationModelsErrorHandler.isModelAssetFailure(plain))

        let directAsset = NSError(domain: "com.apple.UnifiedAssetFramework", code: 2)
        #expect(FoundationModelsErrorHandler.isModelAssetFailure(directAsset))

        let nested = NSError(
            domain: "com.example.outer",
            code: 3,
            userInfo: [NSUnderlyingErrorKey: NSError(domain: "com.apple.ModelManagerServices", code: 4)]
        )
        #expect(FoundationModelsErrorHandler.isModelAssetFailure(nested))

        #expect(FoundationModelsErrorHandler.isRetryable(FoundationModelsError.streamingFailed("timeout")))
        #expect(!FoundationModelsErrorHandler.isRetryable(FoundationModelsError.modelUnavailable("off")))
    }

    @Test("AppAppearanceSettings, LaunchSheet, and layout tokens are usable off the main actor")
    nonisolated func testAppearanceLaunchSheetAndSpacingNonisolated() {
        #expect(AppAppearanceSettings.colorScheme(for: "dark") == .dark)
        #expect(AppAppearanceSettings.colorScheme(for: "light") == .light)
        #expect(AppAppearanceSettings.colorScheme(for: "system") == nil)
        #expect(AppAppearanceSettings.dynamicTypeSize(for: "large") == .large)
        #expect(AppAppearanceSettings.tintColor(for: "purple", in: .dark) == .purple)

        let next = LaunchSheet.afterAvailabilityCheck(
            .unavailable(.modelNotReady),
            current: nil,
            presentedReason: nil,
            hasSeenWelcome: false
        )
        #expect(next == .modelUnavailable(.modelNotReady))

        #expect(Spacing.xSmall < Spacing.small)
        #expect(Spacing.small < Spacing.medium)
        #expect(Spacing.medium < Spacing.large)
        #expect(CornerRadius.small < CornerRadius.pill)
    }
}
