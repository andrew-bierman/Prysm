//
//  NavigationCoordinator.swift
//  Prism
//
//  Based on Foundation-Models-Framework-Example
//

import SwiftUI
import Observation

/// Which section a window shows. Each window has its own.
@Observable
final class NavigationCoordinator {
    var tabSelection: TabSelection = .chat
    var splitViewSelection: TabSelection? = .chat

    /// The section to show at regular width. A split view can clear its selection when it expands.
    var visibleSection: TabSelection {
        splitViewSelection ?? tabSelection
    }

    /// True when the active window is currently showing the primary conversation view.
    var isShowingChat: Bool {
        visibleSection == .chat
    }

    init() {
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
        if tabSelection != tab {
            tabSelection = tab
        }
        if splitViewSelection != tab {
            splitViewSelection = tab
        }
    }
}