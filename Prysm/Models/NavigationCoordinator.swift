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

    @MainActor
    public func navigate(to tab: TabSelection) {
        tabSelection = tab
        splitViewSelection = tab
    }
}