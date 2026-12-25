//
//  AdaptiveNavigationView.swift
//  Prism
//
//  Based on Foundation-Models-Framework-Example
//

import SwiftUI
import FoundationModels

struct AdaptiveNavigationView: View {
    @State private var chatViewModel = ChatViewModel.makeForLaunch()
    @State private var messageText = ""
    @State private var showChatInstructionsSheet = false
    @State private var assistantSelectedTab = 0
    @State private var modelSelectedTab = 0
    @State private var showingInstructionsSheet = false
    @State private var selectedExample: ExampleType?
    @State private var examplesViewModel = ContentViewModel()
    @State private var columnVisibility: NavigationSplitViewVisibility = .automatic
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var navigationCoordinator = NavigationCoordinator.shared

    var body: some View {
        Group {
#if os(iOS)
            if horizontalSizeClass == .regular {
                // iPad or unfolded inner display in regular width
                splitViewNavigation
            } else {
                // iPhone or compact width
                tabBasedNavigation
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
        // Synchronous, so a saved chat never flashes the empty state first.
        .onAppear {
            chatViewModel.restoreSavedConversation()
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
            Tab(TabSelection.chat.displayName, systemImage: TabSelection.chat.systemImage, value: TabSelection.chat) {
                NavigationStack {
                    ChatView(
                        viewModel: $chatViewModel,
                        messageText: $messageText,
                        showInstructionsSheet: $showChatInstructionsSheet
                    )
                }
            }

            Tab(TabSelection.assistant.displayName, systemImage: TabSelection.assistant.systemImage, value: TabSelection.assistant) {
                NavigationStack {
                    AssistantView(
                        selectedTab: $assistantSelectedTab,
                        showingInstructionsSheet: $showingInstructionsSheet,
                        selectedExample: $selectedExample,
                        examplesViewModel: examplesViewModel
                    )
                }
                .environment(chatViewModel)
            }

            Tab(TabSelection.model.displayName, systemImage: TabSelection.model.systemImage, value: TabSelection.model) {
                NavigationStack {
                    ModelView(selectedTab: $modelSelectedTab)
                }
            }

            Tab(TabSelection.settings.displayName, systemImage: TabSelection.settings.systemImage, value: TabSelection.settings) {
                NavigationStack {
                    SettingsView()
                }
                .environment(chatViewModel)
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .adaptableSidebarTabBarPlacement()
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
                ChatView(
                    viewModel: $chatViewModel,
                    messageText: $messageText,
                    showInstructionsSheet: $showChatInstructionsSheet
                )
            }
        case .assistant:
            NavigationStack {
                AssistantView(
                    selectedTab: $assistantSelectedTab,
                    showingInstructionsSheet: $showingInstructionsSheet,
                    selectedExample: $selectedExample,
                    examplesViewModel: examplesViewModel
                )
            }
            .environment(chatViewModel)
        case .model:
            NavigationStack {
                ModelView(selectedTab: $modelSelectedTab)
            }
        case .settings:
            NavigationStack {
                SettingsView()
            }
            .environment(chatViewModel)
        }
    }
}

private extension View {
    @ViewBuilder
    func adaptableSidebarTabBarPlacement() -> some View {
        // Swift 6.3 (Xcode 26.6) has no defaultTabBarPlacement. `#available` still type-checks the call.
#if os(iOS) && compiler(>=6.4)
        if #available(iOS 27.0, *) {
            self.defaultTabBarPlacement(.sidebar)
        } else {
            self
        }
#else
        self
#endif
    }
}

#Preview {
    AdaptiveNavigationView()
}