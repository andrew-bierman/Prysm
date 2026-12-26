//
//  PrysmApp.swift
//  Prysm
//
//  Created by Andrew Bierman on 10/15/25.
//

import SwiftUI
import FoundationModels

enum AppAppearanceSettings {
    static func colorScheme(for mode: String) -> ColorScheme? {
        switch mode {
        case "light":
            return .light
        case "dark":
            return .dark
        default:
            return nil
        }
    }

    static func tintColor(for name: String) -> Color {
        switch name {
        case "purple":
            return .purple
        case "pink":
            return .pink
        case "green":
            return .green
        case "orange":
            return .orange
        default:
            return .blue
        }
    }

    static func dynamicTypeSize(for fontSize: String) -> DynamicTypeSize {
        switch fontSize {
        case "small":
            return .small
        case "large":
            return .large
        case "xlarge":
            return .xLarge
        default:
            return .medium
        }
    }
}

/// The sheet presented over the main window.
enum LaunchSheet: Identifiable, Equatable {
    case welcome
    case modelUnavailable(SystemLanguageModel.Availability.UnavailableReason)

    var id: String {
        switch self {
        case .welcome:
            return "welcome"
        case .modelUnavailable(let reason):
            return "modelUnavailable-\(String(describing: reason))"
        }
    }

    /// The sheet to show after checking model availability. A reason that has
    /// already been presented is not presented again, so "Continue Anyway"
    /// holds when the app returns to the foreground.
    static func afterAvailabilityCheck(
        _ availability: SystemLanguageModel.Availability,
        current: LaunchSheet?,
        presentedReason: SystemLanguageModel.Availability.UnavailableReason?,
        hasSeenWelcome: Bool
    ) -> LaunchSheet? {
        switch availability {
        case .available:
            if case .modelUnavailable = current {
                return hasSeenWelcome ? nil : .welcome
            }
            return current
        case .unavailable(let reason):
            return reason == presentedReason ? current : .modelUnavailable(reason)
        }
    }
}

@main
struct PrysmApp: App {
    @State private var modelService = ModelServiceFactory.makeForLaunch()
    @State private var chatLibrary = ChatLibrary.makeForLaunch()
    @Environment(\.scenePhase) private var scenePhase
    @State private var activeSheet: LaunchSheet?
    @State private var presentedUnavailableReason: SystemLanguageModel.Availability.UnavailableReason?
    @State private var hasPresentedWelcome = false
    @AppStorage("hasSeenWelcome") private var hasSeenWelcome = false
    @AppStorage("appearanceMode") private var appearanceMode = "system"
    @AppStorage("accentColor") private var accentColorName = "blue"
    @AppStorage("fontSize") private var fontSize = "medium"

    var body: some Scene {
        WindowGroup {
            AdaptiveNavigationView(modelService: modelService, chatLibrary: chatLibrary)
#if os(macOS)
            .frame(minWidth: 900, minHeight: 600)
#endif
            .preferredColorScheme(AppAppearanceSettings.colorScheme(for: appearanceMode))
            .tint(AppAppearanceSettings.tintColor(for: accentColorName))
            .dynamicTypeSize(AppAppearanceSettings.dynamicTypeSize(for: fontSize))
            .onAppear {
                checkModelAvailability()
                presentWelcomeIfNeeded()
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .active {
                    checkModelAvailability()
                }
            }
            // Onboarding still follows when the unavailability sheet came first.
            .sheet(item: $activeSheet, onDismiss: { presentWelcomeIfNeeded() }) { sheet in
                switch sheet {
                case .modelUnavailable(let reason):
                    ModelUnavailableView(reason: reason)
                case .welcome:
                    WelcomeView(
                        isPresented: Binding(
                            get: { activeSheet == .welcome },
                            set: { isPresented in
                                if !isPresented && activeSheet == .welcome {
                                    activeSheet = nil
                                }
                            }
                        )
                    )
                }
            }
        }
        .commands {
            CommandMenu("Go") {
                ForEach(Array(TabSelection.allCases.enumerated()), id: \.element) { index, tab in
                    Button(tab.displayName) {
                        NavigationCoordinator.shared.navigate(to: tab)
                    }
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                }
            }
        }
#if os(macOS)
        .defaultSize(width: 1200, height: 800)
#endif
    }

    private func checkModelAvailability() {
        let availability = modelService.availability
        let next = LaunchSheet.afterAvailabilityCheck(
            availability,
            current: activeSheet,
            presentedReason: presentedUnavailableReason,
            hasSeenWelcome: hasSeenWelcome
        )
        if case .unavailable(let reason) = availability {
            presentedUnavailableReason = reason
        } else {
            presentedUnavailableReason = nil
        }
        if next == .welcome {
            hasPresentedWelcome = true
        } else if activeSheet == .welcome {
            // Replaced before it was finished, so it is still owed.
            hasPresentedWelcome = false
        }
        activeSheet = next
    }

    private func presentWelcomeIfNeeded() {
        guard activeSheet == nil, !hasSeenWelcome, !hasPresentedWelcome else { return }
        hasPresentedWelcome = true
        activeSheet = .welcome
    }
}