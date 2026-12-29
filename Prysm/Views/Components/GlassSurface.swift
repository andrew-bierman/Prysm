//
//  GlassSurface.swift
//  Prysm
//

import SwiftUI

/// Applies native Liquid Glass on iOS 26 / macOS 26+ with a `.regularMaterial` fallback on earlier releases.
struct PrysmGlassSurfaceModifier: ViewModifier {
    let cornerRadius: CGFloat
    let isInteractive: Bool

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(iOS 26.0, macOS 26.0, *) {
            content.glassEffect(isInteractive ? .regular.interactive() : .regular, in: shape)
        } else {
            content
                .background(.regularMaterial)
                .clipShape(shape)
        }
    }
}

/// Groups sibling Liquid Glass surfaces into a shared `GlassEffectContainer` on iOS 26 / macOS 26+.
struct PrysmGlassContainer<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: Content

    init(spacing: CGFloat = Spacing.small, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    var body: some View {
        if #available(iOS 26.0, macOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content
            }
        } else {
            content
        }
    }
}

extension View {
    func prysmGlassSurface(cornerRadius: CGFloat, interactive: Bool = false) -> some View {
        modifier(PrysmGlassSurfaceModifier(cornerRadius: cornerRadius, isInteractive: interactive))
    }
}
