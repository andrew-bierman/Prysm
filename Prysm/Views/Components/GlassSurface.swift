//
//  GlassSurface.swift
//  Prysm
//

import SwiftUI

/// Applies native Liquid Glass on iOS 26 / macOS 26+ with Reduce Transparency and earlier-OS fallbacks.
struct PrysmGlassSurfaceModifier: ViewModifier {
    let cornerRadius: CGFloat
    let isInteractive: Bool
    let tint: Color?
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme

    init(cornerRadius: CGFloat, isInteractive: Bool = false, tint: Color? = nil) {
        self.cornerRadius = cornerRadius
        self.isInteractive = isInteractive
        self.tint = tint
    }

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(iOS 26.0, macOS 26.0, *), !reduceTransparency {
            if let tint {
                let tinted = tint.opacity(colorScheme == .dark ? 0.24 : 0.14)
                content.glassEffect(
                    isInteractive ? .regular.tint(tinted).interactive() : .regular.tint(tinted),
                    in: shape
                )
            } else {
                content.glassEffect(isInteractive ? .regular.interactive() : .regular, in: shape)
            }
        } else {
            fallbackSurface(content, shape: shape)
        }
    }

    @ViewBuilder
    private func fallbackSurface(_ content: Content, shape: RoundedRectangle) -> some View {
        let fillTint = tint.map { $0.opacity(colorScheme == .dark ? 0.20 : 0.12) }
        if reduceTransparency {
            content
                .background(opaqueFallbackBackground, in: shape)
                .overlay {
                    if let fillTint { shape.fill(fillTint) }
                }
                .overlay {
                    shape.strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.20 : 0.14), lineWidth: 0.5)
                }
        } else {
            content
                .background(.regularMaterial, in: shape)
                .overlay {
                    if let fillTint { shape.fill(fillTint) }
                }
        }
    }

    private var opaqueFallbackBackground: Color {
#if os(macOS)
        Color(nsColor: .controlBackgroundColor)
#else
        Color(uiColor: .secondarySystemGroupedBackground)
#endif
    }
}

/// Groups sibling Liquid Glass surfaces into a shared `GlassEffectContainer` on iOS 26 / macOS 26+.
struct PrysmGlassContainer<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: Content
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    init(spacing: CGFloat = Spacing.small, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    var body: some View {
        if #available(iOS 26.0, macOS 26.0, *), !reduceTransparency {
            GlassEffectContainer(spacing: spacing) {
                content
            }
        } else {
            content
        }
    }
}

extension View {
    func prysmGlassSurface(cornerRadius: CGFloat, interactive: Bool = false, tint: Color? = nil) -> some View {
        modifier(PrysmGlassSurfaceModifier(cornerRadius: cornerRadius, isInteractive: interactive, tint: tint))
    }
}
