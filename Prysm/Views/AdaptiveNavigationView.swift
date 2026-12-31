//
//  AdaptiveNavigationView.swift
//  Prism
//
//  Based on Foundation-Models-Framework-Example
//

import SwiftUI
import FoundationModels

/// Switches between a tab bar and a sidebar as the width changes, for example when a device unfolds.
///
/// The switch rebuilds every screen, so state that has to survive it is owned here.
struct AdaptiveNavigationView: View {
    let modelService: any ModelService
    @State private var chatViewModel: ChatViewModel
    @State private var messageText = ""
    @State private var showChatInstructionsSheet = false
    @State private var showTokenCount = false
    @State private var assistantSelectedTab = 0
    @State private var modelSelectedTab = 0
    @State private var showingInstructionsSheet = false
    @State private var selectedExample: ExampleType?
    // One per container: a container that goes away empties its own path.
    @State private var compactSettingsPath: [SettingsRoute] = []
    @State private var regularSettingsPath: [SettingsRoute] = []
    @State private var sheetDrafts = SheetDrafts()
    @State private var examplesViewModel: ContentViewModel
    @State private var columnVisibility: NavigationSplitViewVisibility = .automatic
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var navigationCoordinator = NavigationCoordinator()

    init(modelService: any ModelService, chatLibrary: ChatLibrary) {
        self.modelService = modelService
        _chatViewModel = State(initialValue: ChatViewModel.makeForLaunch(service: modelService, library: chatLibrary))
        _examplesViewModel = State(initialValue: ContentViewModel(service: modelService))
#if DEBUG
        if let scene = ScreenshotSeed.scene {
            _assistantSelectedTab = State(initialValue: scene == .tone ? 1 : 0)
            _columnVisibility = State(initialValue: .all)
        }
#endif
    }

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
        .focusedSceneValue(\.navigationCoordinator, navigationCoordinator)
        .focusedSceneValue(\.chatViewModel, chatViewModel)
        .environment(sheetDrafts)
        .onChange(of: showChatInstructionsSheet || showingInstructionsSheet) { _, isEditing in
            if !isEditing { sheetDrafts.endInstructions() }
        }
        .onChange(of: horizontalSizeClass) { _, newValue in
            if newValue == .regular {
                regularSettingsPath = compactSettingsPath
            } else {
                compactSettingsPath = regularSettingsPath
            }
        }
        // Synchronous, so a saved chat never flashes the empty state first.
        .onAppear {
            chatViewModel.restoreSavedConversation()
        }
        .task {
            await chatViewModel.library.loadAll()
        }
    }

    private var tabBasedNavigation: some View {
        TabView(selection: $navigationCoordinator.tabSelection) {
            Tab(TabSelection.chat.displayName, systemImage: TabSelection.chat.systemImage, value: TabSelection.chat) {
                NavigationStack {
                    ChatView(
                        viewModel: $chatViewModel,
                        messageText: $messageText,
                        showInstructionsSheet: $showChatInstructionsSheet,
                        showTokenCount: $showTokenCount
                    )
                }
                .prefersToolbarItemsInVerticalBar()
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
                    ModelView(modelService: modelService, selectedTab: $modelSelectedTab)
                }
            }

            Tab(TabSelection.settings.displayName, systemImage: TabSelection.settings.systemImage, value: TabSelection.settings) {
                NavigationStack(path: $compactSettingsPath) {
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
            SidebarView(selection: $navigationCoordinator.splitViewSelection, viewModel: chatViewModel)
        } detail: {
            detailView
        }
        .navigationSplitViewStyle(.balanced)
        .onAppear {
            navigationCoordinator.restoreSplitViewSelection()
        }
        .onChange(of: navigationCoordinator.splitViewSelection) { _, newValue in
            if let newValue {
                navigationCoordinator.tabSelection = newValue
            }
        }
    }

    @ViewBuilder
    private var detailView: some View {
        switch navigationCoordinator.visibleSection {
        case .chat:
            NavigationStack {
                ChatView(
                    viewModel: $chatViewModel,
                    messageText: $messageText,
                    showInstructionsSheet: $showChatInstructionsSheet,
                    showTokenCount: $showTokenCount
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
                ModelView(modelService: modelService, selectedTab: $modelSelectedTab)
            }
        case .settings:
            NavigationStack(path: $regularSettingsPath) {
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
    AdaptiveNavigationView(modelService: LiveModelService(), chatLibrary: ChatLibrary())
}