//
//  SettingsView.swift
//  Prism
//
//  Based on Foundation-Models-Framework-Example
//

import SwiftUI
import FoundationModels

enum CacheStorageCalculator {
    static func currentCacheByteCount(
        urlCache: URLCache = .shared,
        temporaryDirectory: URL = FileManager.default.temporaryDirectory,
        fileManager: FileManager = .default
    ) -> Int64 {
        var totalBytes = Int64(urlCache.currentDiskUsage)
        if let enumerator = fileManager.enumerator(
            at: temporaryDirectory,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) {
            for case let fileURL as URL in enumerator {
                if let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                   values.isRegularFile == true,
                   let fileSize = values.fileSize {
                    totalBytes += Int64(fileSize)
                }
            }
        }
        return totalBytes
    }

    static func formattedByteCount(_ byteCount: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: max(0, byteCount), countStyle: .file)
    }
}

struct SettingsView: View {
    @Environment(ChatViewModel.self) private var chatViewModel
    @AppStorage("appearanceMode") private var appearanceMode = "system"
    @AppStorage("accentColor") private var accentColorName = "blue"
    @AppStorage("fontSize") private var fontSize = "medium"
    @AppStorage("useBaseInstructions") private var useBaseInstructions = true
    @AppStorage("useCustomInstructions") private var useCustomInstructions = false
    @AppStorage("customInstructions") private var customInstructions = ""
    @State private var observedInstructions: InstructionsSnapshot?
    @State private var cacheSizeText = CacheStorageCalculator.formattedByteCount(0)
    @State private var showingResetAlert = false
    @State private var showingClearHistoryAlert = false
    @State private var showingAbout = false
    @State private var showInstructionsResetAlert = false

    var body: some View {
        Form {
            appearanceSection
            chatSection
            privacySection
            dataSection
            aboutSection
        }
        .onAppear {
            refreshCacheSize()
            observedInstructions = InstructionsSnapshot.load()
        }
        .onChange(of: useBaseInstructions) { _, _ in
            handleInstructionsChange()
        }
        .onChange(of: useCustomInstructions) { _, _ in
            handleInstructionsChange()
        }
        .onChange(of: customInstructions) { _, _ in
            handleInstructionsChange()
        }
        .instructionChangeAlert(viewModel: chatViewModel, isPresented: $showInstructionsResetAlert)
        .navigationTitle("Settings")
#if os(iOS)
        .navigationBarTitleDisplayMode(.large)
#else
        .formStyle(.grouped)
#endif
        .sheet(isPresented: $showingAbout) {
            AboutView()
        }
        .alert("Reset All Settings?", isPresented: $showingResetAlert) {
            Button("Cancel", role: .cancel) { }
            Button("Reset", role: .destructive) {
                resetAllSettings()
            }
        } message: {
            Text("This will reset all settings to their default values. This action cannot be undone.")
        }
    }

    private var appearanceSection: some View {
        Section("Appearance") {
            Picker("Theme", selection: $appearanceMode) {
                Label("System", systemImage: "circle.lefthalf.filled").tag("system")
                Label("Light", systemImage: "sun.max.fill").tag("light")
                Label("Dark", systemImage: "moon.fill").tag("dark")
            }

            Picker("Accent Color", selection: $accentColorName) {
                HStack {
                    Circle().fill(.blue).frame(width: 12, height: 12)
                    Text("Blue")
                }.tag("blue")
                HStack {
                    Circle().fill(.purple).frame(width: 12, height: 12)
                    Text("Purple")
                }.tag("purple")
                HStack {
                    Circle().fill(.pink).frame(width: 12, height: 12)
                    Text("Pink")
                }.tag("pink")
                HStack {
                    Circle().fill(.green).frame(width: 12, height: 12)
                    Text("Green")
                }.tag("green")
                HStack {
                    Circle().fill(.orange).frame(width: 12, height: 12)
                    Text("Orange")
                }.tag("orange")
            }

            Picker("Font Size", selection: $fontSize) {
                Text("Small").tag("small")
                Text("Medium").tag("medium")
                Text("Large").tag("large")
                Text("Extra Large").tag("xlarge")
            }
        }
    }

    private var chatSection: some View {
        Section {
            Toggle("Use Base System Instructions", isOn: $useBaseInstructions)

            NavigationLink(destination: GenerationOptionsView()) {
                Label("Generation Options", systemImage: "slider.horizontal.3")
            }
        } header: {
            Text("Chat")
        } footer: {
            if !useBaseInstructions {
                Text("Base system instructions are disabled. The AI will have no predefined behavior constraints.")
            }
        }
    }

    private var privacySection: some View {
        Section("Privacy & Security") {
            HStack {
                Image(systemName: "lock.shield.fill")
                    .foregroundStyle(.green)
                VStack(alignment: .leading) {
                    Text("On-Device Processing")
                        .font(.subheadline)
                    Text("Your data stays on your device")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Button(role: .destructive) {
                showingClearHistoryAlert = true
            } label: {
                Label("Clear Conversation History", systemImage: "trash")
            }
            .alert("Clear Conversation History?", isPresented: $showingClearHistoryAlert) {
                Button("Cancel", role: .cancel) { }
                Button("Clear", role: .destructive) {
                    clearConversationHistory()
                }
            } message: {
                Text("This will clear the current conversation. This action cannot be undone.")
            }
        }
    }

    private var dataSection: some View {
        Section("Data & Storage") {
            HStack {
                Text("Cache Size")
                Spacer()
                Text(cacheSizeText)
                    .foregroundStyle(.secondary)
            }

            Button("Clear Cache") {
                clearCache()
            }

            let exportText = chatViewModel.formattedTranscriptForExport()
            if exportText.isEmpty {
                Label("Export Conversation", systemImage: "square.and.arrow.up")
                    .foregroundStyle(.secondary)
            } else {
                ShareLink(item: exportText) {
                    Label("Export Conversation", systemImage: "square.and.arrow.up")
                }
            }

            Button("Reset All Settings", role: .destructive) {
                showingResetAlert = true
            }
        }
    }

    private var aboutSection: some View {
        Section {
            Button {
                showingAbout = true
            } label: {
                HStack {
                    Label("About \(AppConfig.appName)", systemImage: "info.circle")
                        .foregroundStyle(.primary)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if let supportURL = AppConfig.supportURL {
                aboutLink("Support", systemImage: "questionmark.circle", destination: supportURL)
            }
            if let privacyURL = AppConfig.privacyURL {
                aboutLink("Privacy Policy", systemImage: "hand.raised", destination: privacyURL)
            }
            if let termsURL = AppConfig.termsURL {
                aboutLink("Terms of Service", systemImage: "doc.text", destination: termsURL)
            }
        }
    }

    private func aboutLink(_ title: LocalizedStringKey, systemImage: String, destination: URL) -> some View {
        Link(destination: destination) {
            HStack {
                Label(title, systemImage: systemImage)
                    .foregroundStyle(.primary)
                Spacer()
                Image(systemName: "arrow.up.forward.square")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func resetAllSettings() {
        SettingsReset.resetAll()
        handleInstructionsChange()
    }

    private func handleInstructionsChange() {
        let snapshot = InstructionsSnapshot.load()
        guard observedInstructions != snapshot else { return }
        observedInstructions = snapshot
        if InstructionChangePolicy.apply(to: chatViewModel) == .needsConfirmation {
            showInstructionsResetAlert = true
        }
    }

    private func refreshCacheSize() {
        let bytes = CacheStorageCalculator.currentCacheByteCount()
        cacheSizeText = CacheStorageCalculator.formattedByteCount(bytes)
    }

    private func clearConversationHistory() {
        chatViewModel.clearChat()
    }

    private func clearCache() {
        // Clear URLCache
        URLCache.shared.removeAllCachedResponses()

        // Clear temporary directory
        let tempDirectory = FileManager.default.temporaryDirectory
        if let tempContents = try? FileManager.default.contentsOfDirectory(at: tempDirectory, includingPropertiesForKeys: nil) {
            for file in tempContents {
                try? FileManager.default.removeItem(at: file)
            }
        }

        // Clear image cache if any
        URLCache.shared.diskCapacity = 0
        URLCache.shared.diskCapacity = 50 * 1024 * 1024 // Reset to 50MB
        URLCache.shared.memoryCapacity = 0
        URLCache.shared.memoryCapacity = 10 * 1024 * 1024 // Reset to 10MB

        refreshCacheSize()
    }
}

struct AboutView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animateGradient = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Spacing.large) {
                    // App Icon and Name
                    VStack(spacing: Spacing.medium) {
                        ZStack {
                            LinearGradient(
                                colors: [.accentColor, .purple, .pink],
                                startPoint: animateGradient ? .topLeading : .bottomTrailing,
                                endPoint: animateGradient ? .bottomTrailing : .topLeading
                            )
                            .mask(
                                Image(systemName: "sparkles")
                                    .font(.system(size: 80))
                            )
                            .frame(width: 100, height: 100)
                        }
                        .onAppear {
                            guard !reduceMotion else { return }
                            withAnimation(.easeInOut(duration: 3).repeatForever(autoreverses: true)) {
                                animateGradient.toggle()
                            }
                        }

                        Text(AppConfig.appName)
                            .font(.largeTitle)
                            .bold()

                        Text(AppConfig.fullVersionString)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top)

                    // Description
                    VStack(spacing: Spacing.medium) {
                        Text("Powered by Apple Intelligence")
                            .font(.headline)

                        Text("\(AppConfig.appName) brings the power of advanced language models to your fingertips, with a focus on privacy, performance, and ease of use.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.horizontal)

                    // Features
                    VStack(alignment: .leading, spacing: Spacing.medium) {
                        Text("Key Features")
                            .font(.headline)
                            .padding(.horizontal)

                        ForEach(features, id: \.title) { feature in
                            HStack(alignment: .top, spacing: Spacing.medium) {
                                Image(systemName: feature.icon)
                                    .foregroundStyle(.tint)
                                    .frame(width: 24)

                                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                                    Text(feature.title)
                                        .font(.subheadline)
                                        .bold()
                                    Text(feature.description)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()
                            }
                            .padding(.horizontal)
                        }
                    }
                    .padding(.vertical)

                    // Credits
                    VStack(spacing: Spacing.small) {
                        Text("Developed by \(AppConfig.developerName)")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        Text("Published by \(AppConfig.publisherName)")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        Text("Built with SwiftUI and FoundationModels")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        Text(AppConfig.copyright)
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                    .padding()
                }
            }
            .navigationTitle("About")
#if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
#endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
#if os(macOS)
        .frame(minWidth: 420, minHeight: 500)
#endif
    }

    private var features: [(title: String, description: String, icon: String)] {
        [
            ("On-Device Processing", "Your conversations stay private with local AI processing", "lock.shield"),
            ("Smart Examples", "Get inspired with curated prompts and templates", "lightbulb"),
            ("Structured Generation", "Create recipes, stories, and more with intelligent formatting", "doc.richtext"),
            ("Adaptive Interface", "Optimized for iPhone, iPad, and Mac", "devices.2"),
            ("Powerful Tools", "Extend capabilities with built-in productivity tools", "wrench.and.screwdriver"),
            ("Customizable", "Tailor the experience to your preferences", "slider.horizontal.3")
        ]
    }
}

#Preview {
    NavigationStack {
        SettingsView()
    }
    .environment(ChatViewModel())
}