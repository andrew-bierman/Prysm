//
//  SettingsAndAssistantPolishTests.swift
//  PrysmTests
//

import Foundation
import Testing
@testable import Prysm

struct SettingsAndAssistantPolishTests {
    @Test("SettingsRoute is Hashable and Sendable across concurrency domains")
    func settingsRouteSendableAndHashable() async {
        let route = await Task.detached {
            let set: Set<SettingsRoute> = [.generationOptions]
            return set.first
        }.value

        #expect(route == .generationOptions)
    }

    @Test("NavigationCoordinator tracks visibleSection, isShowingChat, and restores split selection idempotently")
    @MainActor
    func navigationCoordinatorSectionTracking() {
        let coordinator = NavigationCoordinator()
        coordinator.navigate(to: .chat)
        #expect(coordinator.visibleSection == .chat)
        #expect(coordinator.isShowingChat == true)

        coordinator.navigate(to: .assistant)
        #expect(coordinator.visibleSection == .assistant)
        #expect(coordinator.isShowingChat == false)

        // Simulating a split view transiently clearing its selection falls back to tabSelection and restores cleanly.
        coordinator.splitViewSelection = nil
        #expect(coordinator.visibleSection == .assistant)
        coordinator.restoreSplitViewSelection()
        #expect(coordinator.splitViewSelection == .assistant)
    }

    @Test("CacheStorageCalculator.formattedByteCount produces stable output for identical byte counts")
    func formattedByteCountStability() {
        let zeroFirst = CacheStorageCalculator.formattedByteCount(0)
        let zeroSecond = CacheStorageCalculator.formattedByteCount(0)
        let negative = CacheStorageCalculator.formattedByteCount(-512)
        let megabyte = CacheStorageCalculator.formattedByteCount(1_048_576)

        #expect(zeroFirst == zeroSecond)
        #expect(zeroFirst == negative)
        #expect(megabyte != zeroFirst)
    }
}
