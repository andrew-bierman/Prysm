//
//  AdaptiveNavigationView.swift
//  Prism
//
//  Based on Foundation-Models-Framework-Example
//

import SwiftUI
import FoundationModels

struct AdaptiveNavigationView: View {
    @State private var chatViewModel = ChatViewModel()
    @State private var columnVisibility: NavigationSplitViewVisibility = .automatic
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var navigationCoordinator = NavigationCoordinator.shared

    var body: some View {
        Group {
#if os(iOS)
            if horizontalSizeClass == .compact {
                // iPhone or iPad in compact width
                tabBasedNavigation
            } else {
                // iPad in regular width
                splitViewNavigation
            }
#else
            // macOS always uses split view
            splitViewNavigation
#endif
        }
        .environment(navigationCoordinator)
        .background {
            keyboardShortcutButtons
        }
    }

    private var keyboardShortcutButtons: some View {
        HStack {
            ForEach(Array(TabSelection.allCases.enumerated()), id: \.element) { index, tab in
                Button(tab.displayName) {
                    navigationCoordinator.navigate(to: tab)
                }
                .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
            }
        }
        .frame(width: 0, height: 0)
        .opacity(0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var tabBasedNavigation: some View {
        TabView(selection: $navigationCoordinator.tabSelection) {
            NavigationStack {
                ChatView(viewModel: $chatViewModel)
            }
            .tabItem {
                Label(TabSelection.chat.displayName, systemImage: TabSelection.chat.systemImage)
            }
            .tag(TabSelection.chat)

            NavigationStack {
                AssistantView()
            }
            .environment(chatViewModel)
            .tabItem {
                Label(TabSelection.assistant.displayName, systemImage: TabSelection.assistant.systemImage)
            }
            .tag(TabSelection.assistant)

            NavigationStack {
                ModelView()
            }
            .tabItem {
                Label(TabSelection.model.displayName, systemImage: TabSelection.model.systemImage)
            }
            .tag(TabSelection.model)

            NavigationStack {
                SettingsView()
            }
            .environment(chatViewModel)
            .tabItem {
                Label(TabSelection.settings.displayName, systemImage: TabSelection.settings.systemImage)
            }
            .tag(TabSelection.settings)
        }
        .onChange(of: navigationCoordinator.tabSelection) { _, newValue in
            navigationCoordinator.splitViewSelection = newValue
        }
    }

    private var splitViewNavigation: some View {
        NavigationSplitView(
            columnVisibility: $columnVisibility
        ) {
            SidebarView(selection: $navigationCoordinator.splitViewSelection)
        } detail: {
            detailView
        }
        .navigationSplitViewStyle(.balanced)
        .onChange(of: navigationCoordinator.splitViewSelection) { _, newValue in
            if let newValue {
                navigationCoordinator.tabSelection = newValue
            }
        }
    }

    @ViewBuilder
    private var detailView: some View {
        switch navigationCoordinator.splitViewSelection ?? .chat {
        case .chat:
            NavigationStack {
                ChatView(viewModel: $chatViewModel)
            }
        case .assistant:
            NavigationStack {
                AssistantView()
            }
            .environment(chatViewModel)
        case .model:
            NavigationStack {
                ModelView()
            }
        case .settings:
            NavigationStack {
                SettingsView()
            }
            .environment(chatViewModel)
        }
    }
}

#Preview {
    AdaptiveNavigationView()
}