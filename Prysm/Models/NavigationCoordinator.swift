//
//  NavigationCoordinator.swift
//  Prism
//
//  Based on Foundation-Models-Framework-Example
//

import SwiftUI
import Observation

@Observable
final class NavigationCoordinator {
    @MainActor static let shared = NavigationCoordinator()

    var tabSelection: TabSelection = .chat
    var splitViewSelection: TabSelection? = .chat

    /// The section to show at regular width. A split view can clear its selection when it expands.
    var visibleSection: TabSelection {
        splitViewSelection ?? tabSelection
    }

    private init() {
#if DEBUG
        if let raw = UserDefaults.standard.string(forKey: "uiTestInitialTab"),
           let tab = TabSelection(rawValue: raw) {
            tabSelection = tab
            splitViewSelection = tab
        }
#endif
    }

    /// Highlights the open section again after the split view lost its selection.
    @MainActor
    func restoreSplitViewSelection() {
        if splitViewSelection == nil {
            splitViewSelection = tabSelection
        }
    }

    @MainActor
    public func navigate(to tab: TabSelection) {
        tabSelection = tab
        splitViewSelection = tab
    }
}