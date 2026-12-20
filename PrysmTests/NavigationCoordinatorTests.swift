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
}
