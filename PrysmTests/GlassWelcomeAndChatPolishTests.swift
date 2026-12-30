//
//  GlassWelcomeAndChatPolishTests.swift
//  PrysmTests
//

import Foundation
import SwiftUI
import Testing
@testable import Prysm

@MainActor
struct GlassWelcomeAndChatPolishTests {

    @Test("PrysmShapedGlassSurfaceModifier supports circular and capsule shapes with tint and interactivity")
    func testShapedGlassSurfaceModifier() {
        let circle = PrysmShapedGlassSurfaceModifier(shape: Circle(), isInteractive: false, tint: nil)
        #expect(!circle.isInteractive)
        #expect(circle.tint == nil)

        let capsule = PrysmShapedGlassSurfaceModifier(shape: Capsule(), isInteractive: true, tint: .accentColor)
        #expect(capsule.isInteractive)
        #expect(capsule.tint == .accentColor)

        _ = Image(systemName: "sparkles").prysmGlassSurface(in: Circle())
        _ = Text("New").prysmGlassSurface(in: Capsule(), interactive: true, tint: .accentColor)
    }

    @Test("WelcomePageView compares equal by content and differs when any field changes")
    func testWelcomePageViewEquatable() {
        let base = WelcomePageView(
            title: "Privacy First",
            subtitle: "Local AI",
            systemImage: "lock.shield",
            description: "Stays on device.",
            gradient: [.green, .blue]
        )
        let identical = WelcomePageView(
            title: "Privacy First",
            subtitle: "Local AI",
            systemImage: "lock.shield",
            description: "Stays on device.",
            gradient: [.green, .blue]
        )
        let differentTitle = WelcomePageView(
            title: "Different",
            subtitle: "Local AI",
            systemImage: "lock.shield",
            description: "Stays on device.",
            gradient: [.green, .blue]
        )
        let differentGradient = WelcomePageView(
            title: "Privacy First",
            subtitle: "Local AI",
            systemImage: "lock.shield",
            description: "Stays on device.",
            gradient: [.blue, .purple]
        )

        #expect(base == identical)
        #expect(base != differentTitle)
        #expect(base != differentGradient)
    }

    @Test("MarkdownRenderer underlines multiple links using typed AttributeScopes without touching surrounding text")
    func testTypedAttributeScopesLinkUnderlining() {
        let attributed = MarkdownRenderer.parseInlineAttributedString(
            "Compare [Apple](https://apple.com) and [Swift](https://swift.org) in **bold**."
        )
        let underlined = attributed.runs
            .filter { $0[AttributeScopes.SwiftUIAttributes.UnderlineStyleAttribute.self] == .single }
            .map { String(attributed[$0.range].characters) }

        #expect(underlined == ["Apple", "Swift"])

        let links = attributed.runs
            .compactMap { $0[AttributeScopes.FoundationAttributes.LinkAttribute.self]?.absoluteString }
        #expect(links == ["https://apple.com", "https://swift.org"])
    }
}
