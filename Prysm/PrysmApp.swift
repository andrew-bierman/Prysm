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

@main
struct PrysmApp: App {
    private enum ActiveSheet: Identifiable, Equatable {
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
    }

    @Environment(\.scenePhase) private var scenePhase
    @State private var activeSheet: ActiveSheet?
    @AppStorage("hasSeenWelcome") private var hasSeenWelcome = false
    @AppStorage("appearanceMode") private var appearanceMode = "system"
    @AppStorage("accentColor") private var accentColorName = "blue"
    @AppStorage("fontSize") private var fontSize = "medium"

    var body: some Scene {
        WindowGroup {
            AdaptiveNavigationView()
#if os(macOS)
            .frame(minWidth: 900, minHeight: 600)
#endif
            .preferredColorScheme(AppAppearanceSettings.colorScheme(for: appearanceMode))
            .tint(AppAppearanceSettings.tintColor(for: accentColorName))
            .dynamicTypeSize(AppAppearanceSettings.dynamicTypeSize(for: fontSize))
            .onAppear {
                checkModelAvailability()
                if activeSheet == nil && !hasSeenWelcome {
                    activeSheet = .welcome
                }
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .active {
                    checkModelAvailability()
                }
            }
            .sheet(item: $activeSheet) { sheet in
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
        let model = SystemLanguageModel.default
        switch model.availability {
        case .available:
            if case .modelUnavailable = activeSheet {
                activeSheet = !hasSeenWelcome ? .welcome : nil
            }
        case .unavailable(let reason):
            activeSheet = .modelUnavailable(reason)
        }
    }
}