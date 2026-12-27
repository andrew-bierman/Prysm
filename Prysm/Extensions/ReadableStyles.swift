//
//  ReadableStyles.swift
//  Prysm
//
//  Text colors with a contrast of at least 4.5 to 1. The system's gray and red
//  stay below that on light backgrounds.
//

import SwiftUI

nonisolated struct SecondaryTextStyle: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color {
        environment.colorScheme == .dark ? .secondary : Color(white: 0.36)
    }
}

nonisolated struct DestructiveTextStyle: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color {
        guard environment.isEnabled else { return .secondary }
        return environment.colorScheme == .dark ? .red : Color(red: 0.760, green: 0.070, blue: 0.100)
    }
}

nonisolated extension ShapeStyle where Self == SecondaryTextStyle {
    static var secondaryText: SecondaryTextStyle { SecondaryTextStyle() }
}

nonisolated extension ShapeStyle where Self == DestructiveTextStyle {
    static var destructiveText: DestructiveTextStyle { DestructiveTextStyle() }
}

/// Tints controls with the chosen accent color.
struct AccentTint: ViewModifier {
    let accentColorName: String
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content.tint(AppAppearanceSettings.tintColor(for: accentColorName, in: colorScheme))
    }
}
