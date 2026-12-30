//
//  NavigationCoordinatorTests.swift
//  PrysmTests
//

import Foundation
import Observation
import os
import Testing
@testable import Prysm

@Suite(.serialized)
@MainActor
struct NavigationCoordinatorTests {

    private static let initialTabKey = "uiTestInitialTab"

    private func withUITestInitialTab(_ value: String?, perform body: () -> Void) {
        let defaults = UserDefaults.standard
        let previous = defaults.object(forKey: Self.initialTabKey)
        if let value {
            defaults.set(value, forKey: Self.initialTabKey)
        } else {
            defaults.removeObject(forKey: Self.initialTabKey)
        }
        defer {
            if let previous {
                defaults.set(previous, forKey: Self.initialTabKey)
            } else {
                defaults.removeObject(forKey: Self.initialTabKey)
            }
        }
        body()
    }

    // MARK: - TabSelection

    @Test("TabSelection.allCases lists every tab in sidebar and shortcut order")
    func testTabSelectionCaseOrder() {
        #expect(TabSelection.allCases == [.chat, .assistant, .model, .settings])
        #expect(TabSelection.allCases.count == 4)
    }

    @Test("Every TabSelection case exposes expected rawValue, displayName, systemImage, and description")
    func testTabSelectionMetadata() {
        for tab in TabSelection.allCases {
            switch tab {
            case .chat:
                #expect(tab.rawValue == "chat")
                #expect(tab.displayName == "Chat")
                #expect(tab.systemImage == "message.fill")
                #expect(tab.description == "Start a conversation")
            case .assistant:
                #expect(tab.rawValue == "assistant")
                #expect(tab.displayName == "Assistant")
                #expect(tab.systemImage == "wand.and.stars")
                #expect(tab.description == "Configure AI behavior")
            case .model:
                #expect(tab.rawValue == "model")
                #expect(tab.displayName == "Model")
                #expect(tab.systemImage == "brain")
                #expect(tab.description == "Choose language model")
            case .settings:
                #expect(tab.rawValue == "settings")
                #expect(tab.displayName == "Settings")
                #expect(tab.systemImage == "gearshape.fill")
                #expect(tab.description == "App preferences")
            }
        }
    }

    @Test("TabSelection metadata fields are non-empty, trimmed, and unique across all cases")
    func testTabSelectionMetadataUniqueness() {
        let tabs = TabSelection.allCases

        for tab in tabs {
            for field in [tab.rawValue, tab.displayName, tab.systemImage, tab.description] {
                #expect(!field.isEmpty)
                #expect(field == field.trimmingCharacters(in: .whitespacesAndNewlines))
            }
        }

        #expect(Set(tabs.map(\.rawValue)).count == tabs.count)
        #expect(Set(tabs.map(\.displayName)).count == tabs.count)
        #expect(Set(tabs.map(\.systemImage)).count == tabs.count)
        #expect(Set(tabs.map(\.description)).count == tabs.count)
    }

    @Test("TabSelection raw values round-trip through init(rawValue:)")
    func testTabSelectionRawValueRoundTrip() {
        for tab in TabSelection.allCases {
            #expect(TabSelection(rawValue: tab.rawValue) == tab)
        }
    }

    @Test(
        "TabSelection rejects unknown, empty, case-mismatched, and padded raw values",
        arguments: ["", "Chat", "CHAT", " chat", "chat ", "unknown", "models", "setting"]
    )
    func testTabSelectionInvalidRawValues(rawValue: String) {
        #expect(TabSelection(rawValue: rawValue) == nil)
    }

    @Test("TabSelection cases behave consistently as Equatable and Hashable keys")
    func testTabSelectionHashableAndEquatable() {
        let tabs = TabSelection.allCases
        #expect(Set(tabs).count == tabs.count)

        var labelsByTab: [TabSelection: String] = [:]
        for tab in tabs {
            labelsByTab[tab] = tab.displayName
        }

        #expect(labelsByTab.count == tabs.count)
        for tab in tabs {
            #expect(labelsByTab[tab] == tab.displayName)
            for other in tabs where other != tab {
                #expect(tab != other)
            }
        }
    }

    // MARK: - Initial State

    @Test("Default selection is chat across tabSelection, splitViewSelection, and visibleSection")
    func testDefaultSelection() {
        withUITestInitialTab(nil) {
            let coordinator = NavigationCoordinator()

            #expect(coordinator.tabSelection == .chat)
            #expect(coordinator.splitViewSelection == .chat)
            #expect(coordinator.visibleSection == .chat)
        }
    }

#if DEBUG
    @Test("uiTestInitialTab initializes every valid TabSelection case")
    func testUITestInitialTabValidCases() {
        for tab in TabSelection.allCases {
            withUITestInitialTab(tab.rawValue) {
                let coordinator = NavigationCoordinator()

                #expect(coordinator.tabSelection == tab)
                #expect(coordinator.splitViewSelection == tab)
                #expect(coordinator.visibleSection == tab)
            }
        }
    }

    @Test(
        "Invalid uiTestInitialTab values fall back to chat",
        arguments: ["", "invalid", "Settings", "CHAT", " chat", "42"]
    )
    func testUITestInitialTabInvalidValuesFallback(rawValue: String) {
        withUITestInitialTab(rawValue) {
            let coordinator = NavigationCoordinator()

            #expect(coordinator.tabSelection == .chat)
            #expect(coordinator.splitViewSelection == .chat)
            #expect(coordinator.visibleSection == .chat)
        }
    }

    @Test("Changing uiTestInitialTab after init does not mutate an existing coordinator")
    func testUITestInitialTabReadOnlyAtInit() {
        withUITestInitialTab("assistant") {
            let coordinator = NavigationCoordinator()
            #expect(coordinator.tabSelection == .assistant)
            #expect(coordinator.splitViewSelection == .assistant)

            UserDefaults.standard.set("settings", forKey: Self.initialTabKey)

            #expect(coordinator.tabSelection == .assistant)
            #expect(coordinator.splitViewSelection == .assistant)
            #expect(coordinator.visibleSection == .assistant)
        }
    }
#endif

    // MARK: - Tab Switching

    @Test("navigate(to:) updates tabSelection, splitViewSelection, and visibleSection for all tabs")
    func testNavigateAllTabs() {
        let coordinator = NavigationCoordinator()

        for tab in TabSelection.allCases {
            coordinator.navigate(to: tab)
            #expect(coordinator.tabSelection == tab)
            #expect(coordinator.splitViewSelection == tab)
            #expect(coordinator.visibleSection == tab)
        }
    }

    @Test("Sequential and repeated tab switches stay synchronized")
    func testSequentialTabSwitchesAndIdempotency() {
        let coordinator = NavigationCoordinator()
        let sequence: [TabSelection] = [.settings, .settings, .assistant, .model, .chat, .chat, .model]

        for tab in sequence {
            coordinator.navigate(to: tab)
            #expect(coordinator.tabSelection == tab)
            #expect(coordinator.splitViewSelection == tab)
            #expect(coordinator.visibleSection == tab)
        }
    }

    @Test("navigate(to:) resynchronizes after cleared or diverged split-view selection")
    func testNavigateResynchronizesSplitView() {
        let coordinator = NavigationCoordinator()
        coordinator.navigate(to: .assistant)

        coordinator.splitViewSelection = nil
        coordinator.navigate(to: .model)
        #expect(coordinator.tabSelection == .model)
        #expect(coordinator.splitViewSelection == .model)
        #expect(coordinator.visibleSection == .model)

        coordinator.tabSelection = .chat
        coordinator.splitViewSelection = .settings
        coordinator.navigate(to: .assistant)
        #expect(coordinator.tabSelection == .assistant)
        #expect(coordinator.splitViewSelection == .assistant)
        #expect(coordinator.visibleSection == .assistant)
    }

    @Test("Direct tabSelection update leaves non-nil splitViewSelection intact until cleared")
    func testDirectTabSelectionMutation() {
        let coordinator = NavigationCoordinator()
        coordinator.navigate(to: .chat)

        coordinator.tabSelection = .assistant
        #expect(coordinator.tabSelection == .assistant)
        #expect(coordinator.splitViewSelection == .chat)
        #expect(coordinator.visibleSection == .chat)

        coordinator.splitViewSelection = nil
        #expect(coordinator.visibleSection == .assistant)
    }

    // MARK: - Split-View Selection

    @Test("splitViewSelection supports nil fallback without altering tabSelection")
    func testSplitViewSelectionNilFallback() {
        let coordinator = NavigationCoordinator()
        coordinator.navigate(to: .settings)

        coordinator.splitViewSelection = nil
        #expect(coordinator.splitViewSelection == nil)
        #expect(coordinator.tabSelection == .settings)
        #expect(coordinator.visibleSection == .settings)

        coordinator.splitViewSelection = .model
        #expect(coordinator.splitViewSelection == .model)
        #expect(coordinator.tabSelection == .settings)
        #expect(coordinator.visibleSection == .model)
    }

    @Test("visibleSection prefers splitViewSelection over tabSelection and falls back when nil")
    func testVisibleSectionPrecedenceAcrossAllTabs() {
        let coordinator = NavigationCoordinator()

        for tab in TabSelection.allCases {
            coordinator.tabSelection = tab
            coordinator.splitViewSelection = nil
            #expect(coordinator.visibleSection == tab)

            for splitTab in TabSelection.allCases {
                coordinator.splitViewSelection = splitTab
                #expect(coordinator.visibleSection == splitTab)
            }
        }
    }

    @Test("A cleared split view selection keeps showing the open section, and is restored for every tab")
    func testClearedSplitViewSelectionIsRestored() {
        let coordinator = NavigationCoordinator()

        for tab in TabSelection.allCases {
            coordinator.navigate(to: tab)

            coordinator.splitViewSelection = nil
            #expect(coordinator.visibleSection == tab)

            coordinator.restoreSplitViewSelection()
            #expect(coordinator.splitViewSelection == tab)
            #expect(coordinator.visibleSection == tab)

            // Calling restore again is idempotent.
            coordinator.restoreSplitViewSelection()
            #expect(coordinator.splitViewSelection == tab)
            #expect(coordinator.visibleSection == tab)
        }
    }

    @Test("Restoring does not replace an existing split view selection")
    func testRestoreKeepsExistingSelection() {
        let coordinator = NavigationCoordinator()
        coordinator.navigate(to: .model)

        coordinator.splitViewSelection = .settings
        coordinator.restoreSplitViewSelection()
        #expect(coordinator.splitViewSelection == .settings)
        #expect(coordinator.tabSelection == .model)
        #expect(coordinator.visibleSection == .settings)
    }

    @Test("Restoring uses the latest tabSelection after tabSelection changes while splitViewSelection is nil")
    func testRestoreUsesLatestTabSelection() {
        let coordinator = NavigationCoordinator()
        coordinator.navigate(to: .chat)
        coordinator.splitViewSelection = nil

        coordinator.tabSelection = .assistant
        #expect(coordinator.visibleSection == .assistant)

        coordinator.tabSelection = .settings
        #expect(coordinator.visibleSection == .settings)

        coordinator.restoreSplitViewSelection()
        #expect(coordinator.splitViewSelection == .settings)
        #expect(coordinator.visibleSection == .settings)
    }

    // MARK: - Window Isolation & Observation

    @Test("Navigating and mutating split view in one window leaves another where it is")
    func testWindowsAreIndependent() {
        withUITestInitialTab(nil) {
            let first = NavigationCoordinator()
            let second = NavigationCoordinator()

            first.navigate(to: .settings)
            first.splitViewSelection = nil
            first.tabSelection = .model
            first.restoreSplitViewSelection()

            #expect(first.tabSelection == .model)
            #expect(first.splitViewSelection == .model)
            #expect(second.tabSelection == .chat)
            #expect(second.splitViewSelection == .chat)
            #expect(second.visibleSection == .chat)
        }
    }

    @Test("Observation tracks splitViewSelection clear, restore, and no-op restore")
    func testSplitViewSelectionObservation() {
        let coordinator = NavigationCoordinator()
        coordinator.navigate(to: .model)

        let clearedNotified = OSAllocatedUnfairLock(initialState: false)
        withObservationTracking {
            _ = coordinator.splitViewSelection
        } onChange: {
            clearedNotified.withLock { $0 = true }
        }
        coordinator.splitViewSelection = nil
        #expect(clearedNotified.withLock { $0 })

        let restoredNotified = OSAllocatedUnfairLock(initialState: false)
        withObservationTracking {
            _ = coordinator.splitViewSelection
        } onChange: {
            restoredNotified.withLock { $0 = true }
        }
        coordinator.restoreSplitViewSelection()
        #expect(coordinator.splitViewSelection == .model)
        #expect(restoredNotified.withLock { $0 })

        let noopNotified = OSAllocatedUnfairLock(initialState: false)
        withObservationTracking {
            _ = coordinator.splitViewSelection
        } onChange: {
            noopNotified.withLock { $0 = true }
        }
        coordinator.restoreSplitViewSelection()
        #expect(!noopNotified.withLock { $0 })
    }

    @Test("Observation tracks visibleSection through both splitViewSelection and tabSelection fallback")
    func testVisibleSectionObservation() {
        let coordinator = NavigationCoordinator()
        coordinator.navigate(to: .chat)

        let splitChangeNotified = OSAllocatedUnfairLock(initialState: false)
        withObservationTracking {
            _ = coordinator.visibleSection
        } onChange: {
            splitChangeNotified.withLock { $0 = true }
        }
        coordinator.splitViewSelection = .assistant
        #expect(coordinator.visibleSection == .assistant)
        #expect(splitChangeNotified.withLock { $0 })

        coordinator.splitViewSelection = nil
        let fallbackChangeNotified = OSAllocatedUnfairLock(initialState: false)
        withObservationTracking {
            _ = coordinator.visibleSection
        } onChange: {
            fallbackChangeNotified.withLock { $0 = true }
        }
        coordinator.tabSelection = .settings
        #expect(coordinator.visibleSection == .settings)
        #expect(fallbackChangeNotified.withLock { $0 })
    }

    @Test("Redundant navigate(to:) suppresses @Observable notifications when already on the target tab")
    func testRedundantNavigateSuppressesObservation() {
        let coordinator = NavigationCoordinator()
        coordinator.navigate(to: .model)

        let noopNotified = OSAllocatedUnfairLock(initialState: false)
        withObservationTracking {
            _ = coordinator.tabSelection
            _ = coordinator.splitViewSelection
        } onChange: {
            noopNotified.withLock { $0 = true }
        }
        coordinator.navigate(to: .model)
        #expect(!noopNotified.withLock { $0 })

        // If splitViewSelection was cleared while tabSelection stayed .model, navigate(to: .model) restores it and notifies.
        coordinator.splitViewSelection = nil
        let splitRestoreNotified = OSAllocatedUnfairLock(initialState: false)
        withObservationTracking {
            _ = coordinator.splitViewSelection
        } onChange: {
            splitRestoreNotified.withLock { $0 = true }
        }
        coordinator.navigate(to: .model)
        #expect(coordinator.splitViewSelection == .model)
        #expect(splitRestoreNotified.withLock { $0 })
    }
}
