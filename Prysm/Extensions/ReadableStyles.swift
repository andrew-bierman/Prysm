//
//  ReadableStyles.swift
//  Prysm
//
//  Text colors with a contrast of at least 4.5 to 1. The system's gray, red,
//  green and yellow stay below that on light backgrounds.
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

nonisolated struct PositiveTextStyle: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color {
        environment.colorScheme == .dark ? .green : Color(red: 0.118, green: 0.482, blue: 0.204)
    }
}

nonisolated struct RatingStarStyle: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color {
        environment.colorScheme == .dark ? .yellow : Color(red: 0.550, green: 0.400, blue: 0)
    }
}

nonisolated extension ShapeStyle where Self == SecondaryTextStyle {
    static var secondaryText: SecondaryTextStyle { SecondaryTextStyle() }
}

nonisolated extension ShapeStyle where Self == DestructiveTextStyle {
    static var destructiveText: DestructiveTextStyle { DestructiveTextStyle() }
}

nonisolated extension ShapeStyle where Self == PositiveTextStyle {
    static var positiveText: PositiveTextStyle { PositiveTextStyle() }
}

nonisolated extension ShapeStyle where Self == RatingStarStyle {
    static var ratingStar: RatingStarStyle { RatingStarStyle() }
}

/// Fills prominent buttons with the chosen accent color, dark enough for their
/// white text in dark appearance too.
struct ProminentButtonTint: ViewModifier {
    @AppStorage("accentColor") private var accentColorName = "blue"

    func body(content: Content) -> some View {
        content.tint(AppAppearanceSettings.bubbleColor(for: accentColorName))
    }
}

/// Tints controls with the chosen accent color.
struct AccentTint: ViewModifier {
    let accentColorName: String
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content.tint(AppAppearanceSettings.tintColor(for: accentColorName, in: colorScheme))
    }
}
