//
//  PrysmApp.swift
//  Prysm
//
//  Created by Andrew Bierman on 10/15/25.
//

import SwiftUI
import FoundationModels

nonisolated enum AppAppearanceSettings {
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

    /// The system's accent colors are too light to read as text on a light background.
    static func tintColor(for name: String, in colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? tintColor(for: name) : bubbleColor(for: name)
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

    /// The fill of a sent message. Darker than the tint, so that white text on
    /// it is readable in light and dark appearance.
    static func bubbleColor(for name: String) -> Color {
        switch name {
        case "purple":
            return Color(red: 0.557, green: 0.247, blue: 0.749)
        case "pink":
            return Color(red: 0.788, green: 0.094, blue: 0.290)
        case "green":
            return Color(red: 0.118, green: 0.482, blue: 0.204)
        case "orange":
            return Color(red: 0.702, green: 0.290, blue: 0)
        default:
            return Color(red: 0, green: 0.384, blue: 0.800)
        }
    }

    static let bubbleTextColor = Color.white

    /// Nil follows the system, including its accessibility sizes.
    static func dynamicTypeSize(for fontSize: String) -> DynamicTypeSize? {
        switch fontSize {
        case "small":
            return .small
        case "medium":
            return .medium
        case "large":
            return .large
        case "xlarge":
            return .xLarge
        default:
            return nil
        }
    }
}

/// The sheet presented over the main window.
nonisolated enum LaunchSheet: Identifiable, Equatable {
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
    @AppStorage("fontSize") private var fontSize = "system"

    var body: some Scene {
        WindowGroup {
            AdaptiveNavigationView(modelService: modelService, chatLibrary: chatLibrary)
#if os(macOS)
            .frame(minWidth: 900, minHeight: 600)
#endif
            .preferredColorScheme(AppAppearanceSettings.colorScheme(for: appearanceMode))
            .transformEnvironment(\.dynamicTypeSize) { size in
                if let chosenSize = AppAppearanceSettings.dynamicTypeSize(for: fontSize) {
                    size = chosenSize
                }
            }
            .onAppear {
                checkModelAvailability()
                presentWelcomeIfNeeded()
            }
            .onChange(of: scenePhase) { _, newPhase in
                chatLibrary.saveUnwrittenChats()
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
            // After the sheet, so that its buttons get the tint too
            .modifier(AccentTint(accentColorName: accentColorName))
        }
        .commands {
            ChatCommands()
        }
#if os(macOS) || os(visionOS)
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