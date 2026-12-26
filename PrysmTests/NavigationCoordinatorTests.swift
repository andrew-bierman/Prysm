//
//  NavigationCoordinatorTests.swift
//  PrysmTests
//

import Testing
@testable import Prysm

@MainActor
struct NavigationCoordinatorTests {

    @Test("Default selection is chat")
    func testDefaultSelection() {
        let coordinator = NavigationCoordinator.shared
        coordinator.navigate(to: .chat)

        #expect(coordinator.tabSelection == .chat)
        #expect(coordinator.splitViewSelection == .chat)
    }

    @Test("navigate(to:) updates both tabSelection and splitViewSelection for all tabs")
    func testNavigateAllTabs() {
        let coordinator = NavigationCoordinator.shared
        defer { coordinator.navigate(to: .chat) }

        for tab in TabSelection.allCases {
            coordinator.navigate(to: tab)
            #expect(coordinator.tabSelection == tab)
            #expect(coordinator.splitViewSelection == tab)
        }
    }

    @Test("splitViewSelection supports nil fallback without altering tabSelection")
    func testSplitViewSelectionNilFallback() {
        let coordinator = NavigationCoordinator.shared
        coordinator.navigate(to: .settings)
        defer { coordinator.navigate(to: .chat) }

        coordinator.splitViewSelection = nil
        #expect(coordinator.splitViewSelection == nil)
        #expect(coordinator.tabSelection == .settings)

        coordinator.splitViewSelection = .model
        #expect(coordinator.splitViewSelection == .model)
    }

    @Test("A cleared split view selection keeps showing the open section, and is restored")
    func testClearedSplitViewSelectionIsRestored() {
        let coordinator = NavigationCoordinator.shared
        coordinator.navigate(to: .model)
        defer { coordinator.navigate(to: .chat) }

        coordinator.splitViewSelection = nil
        #expect(coordinator.visibleSection == .model)

        coordinator.restoreSplitViewSelection()
        #expect(coordinator.splitViewSelection == .model)
    }

    @Test("Restoring does not replace an existing split view selection")
    func testRestoreKeepsExistingSelection() {
        let coordinator = NavigationCoordinator.shared
        coordinator.navigate(to: .model)
        defer { coordinator.navigate(to: .chat) }

        coordinator.splitViewSelection = .settings
        coordinator.restoreSplitViewSelection()
        #expect(coordinator.splitViewSelection == .settings)
        #expect(coordinator.visibleSection == .settings)
    }
}
