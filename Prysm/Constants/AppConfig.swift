//
//  AppConfig.swift
//  Prism
//
//  Centralized app configuration and branding
//

import Foundation
import SwiftUI

/// Central configuration for app branding and metadata
enum AppConfig {

    // MARK: - Branding

    /// The display name of the app
    static let appName = "Prysm AI"

    /// Short name for compact displays
    static let appShortName = "Prysm"

    /// The app's tagline
    static let tagline = "Your AI companion powered by Apple Intelligence"

    /// Bundle identifier base (without platform suffix)
    static let bundleIdBase = "andrewbierman.prysm"

    /// Developer name
    static let developerName = "Andrew Bierman"

    /// Publisher name
    static let publisherName = "Bierman Collective"

    // MARK: - AI Assistant Identity

    /// How the AI introduces itself
    static let assistantName = "Prysm AI"

    /// Base instructions for the AI
    static let assistantInstructions = """
        You are \(assistantName), an AI assistant powered by Apple's Foundation Models framework.
        Provide clear, concise, and accurate responses.
        """

    /// Welcome message for new users
    static let welcomeTitle = "Welcome to \(appName)"

    /// Welcome subtitle
    static let welcomeSubtitle = tagline

    // MARK: - Feature Flags

    /// Whether to show pro features (Cloud Pro Model, pro tools, etc.)
    /// Set to false to hide all pro features that don't exist yet
    static let showProFeatures = false

    /// Whether to enable developer mode options
    static let enableDeveloperMode = false

    // MARK: - App Store Metadata

    /// App subtitle (30 characters max)
    static let appSubtitle = "Private On-Device AI Chat"

    /// Promotional text (170 characters max) - can be updated anytime
    static let promotionalText = "Chat with an AI assistant that runs completely on your iPhone, iPad, or Mac. Fast, private, and free—no account, no cloud, and no subscription."

    /// App Store keywords (100 characters total)
    static let keywords = [
        "AI", "assistant", "chat", "Apple Intelligence",
        "on-device", "private", "privacy",
        "writing", "offline", "productivity", "notes"
    ]

    /// App Store description
    static let appDescription = """
    Prysm AI is a private AI assistant that runs directly on your iPhone, iPad, and Mac using Apple Intelligence. No account, no cloud servers, and no subscriptions—your conversations stay on your device.

    KEY FEATURES:

    ● 100% On-Device Privacy
    Every message is processed locally on your Apple device. Your chats never leave your hardware and are never used to train external models.

    ● Fast, Natural Conversations
    Stream responses live, set custom instructions to match your style, and search or export past conversations as Markdown anytime.

    ● Built-In Creative & Productivity Tools
    Draft recipes, travel itineraries, emails, book summaries, stories, and product reviews with structured templates and curated prompt examples.

    ● Works Offline & Across Your Devices
    Designed specifically for iPhone, iPad, and Mac with Light and Dark appearance, customizable themes, Dynamic Type, and VoiceOver support.

    ● Completely Free
    No subscriptions, no API keys, no ads, and no tracking.

    PERFECT FOR:
    • Writers, students, and researchers
    • Professionals drafting notes and emails
    • Anyone who wants helpful AI without sending personal data to the cloud
    """

    /// What's New text for updates
    static let whatsNew = """
    • Responses now stream live as they are generated
    • Clear guidance when Apple Intelligence is unavailable on your device
    • New empty-chat state and loading indicator
    • Custom instructions now apply to chat conversations
    """

    /// App category
    static let appCategory = "Productivity"

    /// Secondary category
    static let secondaryCategory = "Utilities"

    /// Content rating (17+ for App Store Review; maps to 18+ on OS 26+ global rating scale)
    static let contentRating = "17+"

    /// Copyright text
    static var copyright: String {
        let year = Calendar(identifier: .gregorian).component(.year, from: Date())
        return "© \(year) \(developerName). All rights reserved."
    }

    // MARK: - App Store Screenshots

    /// Screenshot captions for App Store (5 screenshots recommended)
    static let screenshotCaptions = [
        "Natural AI Conversations",
        "Creative Content Tools",
        "Complete Privacy",
        "Beautiful Dark Mode",
        "Works on iPhone, iPad & Mac"
    ]

    /// App preview video script (30 seconds max)
    static let appPreviewScript = """
    Opening: "Meet Prysm AI - Your private AI assistant"
    0-5s: Show app launch and welcome screen
    5-10s: Demo conversation with AI
    10-15s: Show content generation tools
    15-20s: Highlight privacy features
    20-25s: Show customization options
    25-30s: End card with "Download Prysm AI Today"
    """

    // MARK: - Review Prompts

    /// When to show review prompt (after X uses)
    static let reviewPromptThreshold = 10

    /// Review prompt message
    static let reviewPromptMessage = "Enjoying Prysm AI? Would you mind taking a moment to rate us?"

    // MARK: - Search Ads

    /// Search ads metadata
    static let searchAdsKeywords = [
        "AI chat app",
        "GPT app",
        "AI assistant iOS",
        "private AI",
        "on-device AI",
        "Apple Intelligence app"
    ]

    // MARK: - URLs

    /// Canonical support destination
    static let supportURL = URL(string: "https://github.com/andrew-bierman/Prysm/issues")

    /// Canonical privacy policy destination
    static let privacyURL = URL(string: "https://biermancollective.com/privacy-policy")

    /// Canonical terms of service destination
    static let termsURL = URL(string: "https://github.com/andrew-bierman/Prysm/blob/main/TERMS.md")

    // MARK: - Version Info

    /// Current app version
    static var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }

    /// Build number
    static var buildNumber: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
    }

    /// Full version string
    static var fullVersionString: String {
        "Version \(appVersion) (\(buildNumber))"
    }

    // MARK: - Theme Colors

    /// Primary brand color
    static let primaryColor = Color.purple

    /// Secondary brand color
    static let secondaryColor = Color.blue

    /// Accent color for UI elements
    static let accentColor = Color.accentColor

    // MARK: - Limits

    /// Maximum message length
    static let maxMessageLength = 4000

    /// Maximum conversation history
    static let maxConversationHistory = 100

    /// Default token limit
    static let defaultMaxTokens = 2048
}

// MARK: - Helper Extensions

extension AppConfig {

    /// Get the appropriate app name based on available width
    static func appName(for width: CGFloat) -> String {
        width < 150 ? appShortName : appName
    }

    /// Format the app name with optional trademark
    static func formattedAppName(includeTM: Bool = false) -> String {
        includeTM ? "\(appName)™" : appName
    }

    /// Get platform-specific bundle ID
    static var platformBundleId: String {
        #if os(iOS)
        return "\(bundleIdBase).ios"
        #elseif os(macOS)
        return "\(bundleIdBase).macos"
        #else
        return bundleIdBase
        #endif
    }
}