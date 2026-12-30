//
//  GlassSurface.swift
//  Prysm
//

import SwiftUI

/// Applies native Liquid Glass on iOS 26 / macOS 26+ with Reduce Transparency, visionOS, and earlier-OS fallbacks.
struct PrysmShapedGlassSurfaceModifier<GlassShape: InsettableShape>: ViewModifier {
    let shape: GlassShape
    let isInteractive: Bool
    let tint: Color?
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme

    init(shape: GlassShape, isInteractive: Bool = false, tint: Color? = nil) {
        self.shape = shape
        self.isInteractive = isInteractive
        self.tint = tint
    }

    func body(content: Content) -> some View {
#if !os(visionOS)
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
            fallbackSurface(content)
        }
#else
        fallbackSurface(content)
#endif
    }

    @ViewBuilder
    private func fallbackSurface(_ content: Content) -> some View {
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
#elseif os(visionOS)
        Color(uiColor: .secondarySystemBackground)
#else
        Color(uiColor: .secondarySystemGroupedBackground)
#endif
    }
}

/// Applies native Liquid Glass to a continuous rounded rectangle on iOS 26 / macOS 26+.
struct PrysmGlassSurfaceModifier: ViewModifier {
    let cornerRadius: CGFloat
    let isInteractive: Bool
    let tint: Color?

    init(cornerRadius: CGFloat, isInteractive: Bool = false, tint: Color? = nil) {
        self.cornerRadius = cornerRadius
        self.isInteractive = isInteractive
        self.tint = tint
    }

    func body(content: Content) -> some View {
        content.modifier(
            PrysmShapedGlassSurfaceModifier(
                shape: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous),
                isInteractive: isInteractive,
                tint: tint
            )
        )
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
#if !os(visionOS)
        if #available(iOS 26.0, macOS 26.0, *), !reduceTransparency {
            GlassEffectContainer(spacing: spacing) {
                content
            }
        } else {
            content
        }
#else
        content
#endif
    }
}

extension View {
    func prysmGlassSurface(cornerRadius: CGFloat, interactive: Bool = false, tint: Color? = nil) -> some View {
        modifier(PrysmGlassSurfaceModifier(cornerRadius: cornerRadius, isInteractive: interactive, tint: tint))
    }

    func prysmGlassSurface<S: InsettableShape>(in shape: S, interactive: Bool = false, tint: Color? = nil) -> some View {
        modifier(PrysmShapedGlassSurfaceModifier(shape: shape, isInteractive: interactive, tint: tint))
    }
}
