//
//  SettingsView.swift
//  Prism
//
//  Based on Foundation-Models-Framework-Example
//

import Foundation
import SwiftUI
import FoundationModels

nonisolated enum CacheStorageCalculator {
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

    static func clearTemporaryDirectory(
        _ temporaryDirectory: URL = FileManager.default.temporaryDirectory,
        fileManager: FileManager = .default
    ) {
        guard let tempContents = try? fileManager.contentsOfDirectory(
            at: temporaryDirectory,
            includingPropertiesForKeys: nil
        ) else {
            return
        }
        for file in tempContents {
            try? fileManager.removeItem(at: file)
        }
    }

    static func formattedByteCount(_ byteCount: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: max(0, byteCount), countStyle: .file)
    }
}

/// Screens pushed from Settings. The path is owned by `AdaptiveNavigationView`.
nonisolated enum SettingsRoute: Hashable {
    case generationOptions
}

struct SettingsView: View {
    @Environment(ChatViewModel.self) private var chatViewModel
    @AppStorage("appearanceMode") private var appearanceMode = "system"
    @AppStorage("accentColor") private var accentColorName = "blue"
    @AppStorage("fontSize") private var fontSize = "system"
    @AppStorage("useBaseInstructions") private var useBaseInstructions = true
    @AppStorage("useCustomInstructions") private var useCustomInstructions = false
    @AppStorage("customInstructions") private var customInstructions = ""
    @State private var observedInstructions: InstructionsSnapshot?
    @State private var cacheSizeText = CacheStorageCalculator.formattedByteCount(0)
    @State private var isClearingCache = false
    @State private var showingResetAlert = false
    @State private var showingDeleteAllAlert = false
    @State private var showingDeleteAllFailedAlert = false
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
            observedInstructions = InstructionsSnapshot.load()
        }
        .task {
            await refreshCacheSize()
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
        .formStyle(.grouped)
        .readableFormWidth()
        .navigationTitle("Settings")
        .navigationDestination(for: SettingsRoute.self) { route in
            switch route {
            case .generationOptions:
                GenerationOptionsView(limits: chatViewModel.generationLimits)
            }
        }
#if os(iOS)
        .navigationBarTitleDisplayMode(.large)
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
        Section {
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

#if !os(macOS)
            // Text on macOS does not follow the Dynamic Type size
            Picker("Font Size", selection: $fontSize) {
                Text("System").tag("system")
                Text("Small").tag("small")
                Text("Medium").tag("medium")
                Text("Large").tag("large")
                Text("Extra Large").tag("xlarge")
            }
#endif
        } header: {
            Text("Appearance")
                .textCase(nil)
                .foregroundStyle(.secondaryText)
        }
    }

    private var chatSection: some View {
        Section {
            Toggle("Use Base System Instructions", isOn: $useBaseInstructions)

            NavigationLink(value: SettingsRoute.generationOptions) {
                Label("Generation Options", systemImage: "slider.horizontal.3")
            }
        } header: {
            Text("Chat")
                .textCase(nil)
                .foregroundStyle(.secondaryText)
        } footer: {
            if !useBaseInstructions {
                Text("Base system instructions are disabled. The AI will have no predefined behavior constraints.")
                    .foregroundStyle(.secondaryText)
            }
        }
    }

    private var privacySection: some View {
        Section {
            Label {
                VStack(alignment: .leading) {
                    Text("On-Device Processing")
                        .font(.subheadline)
                    Text("Your data stays on your device")
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                }
            } icon: {
                Image(systemName: "lock.shield.fill")
                    .foregroundStyle(.green)
            }

            Button(role: .destructive) {
                showingDeleteAllAlert = true
            } label: {
                Label("Delete All Chats", systemImage: "trash")
                    .foregroundStyle(.destructiveText)
            }
            .disabled(!chatViewModel.library.hasLoadedAll || chatViewModel.library.chats.isEmpty)
            .alert("Delete All Chats?", isPresented: $showingDeleteAllAlert) {
                Button("Cancel", role: .cancel) { }
                Button("Delete All", role: .destructive) {
                    showingDeleteAllFailedAlert = !chatViewModel.library.deleteAll()
                }
            } message: {
                Text("^[\(chatViewModel.library.chats.count) saved chat](inflect: true) will be deleted, including chats open in other windows. This action cannot be undone.")
            }
            .alert("Some chats could not be deleted. Try again.", isPresented: $showingDeleteAllFailedAlert) {
                Button("OK") { }
            }
        } header: {
            Text("Privacy & Security")
                .textCase(nil)
                .foregroundStyle(.secondaryText)
        }
    }

    private var dataSection: some View {
        Section {
            LabeledContent("Cache Size") {
                Text(cacheSizeText)
                    .foregroundStyle(.secondaryText)
            }

            Button("Clear Cache") {
                clearCache()
            }
            .disabled(isClearingCache)

            ShareChatLink(title: "Export Conversation", chat: chatViewModel.savedChat)

            Button(role: .destructive) {
                showingResetAlert = true
            } label: {
                Text("Reset All Settings")
                    .foregroundStyle(.destructiveText)
            }
        } header: {
            Text("Data & Storage")
                .textCase(nil)
                .foregroundStyle(.secondaryText)
        }
    }

    private var aboutSection: some View {
        Section {
            Button {
                showingAbout = true
            } label: {
                Label("About \(AppConfig.appName)", systemImage: "info.circle")
                    .foregroundStyle(.primary)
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
                    .foregroundStyle(.secondaryText)
                    .accessibilityHidden(true)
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

    private func refreshCacheSize() async {
        let bytes = await Task.detached(priority: .utility) {
            CacheStorageCalculator.currentCacheByteCount()
        }.value
        cacheSizeText = CacheStorageCalculator.formattedByteCount(bytes)
    }

    private func clearCache() {
        guard !isClearingCache else { return }
        isClearingCache = true
        Task { @MainActor in
            defer { isClearingCache = false }
            URLCache.shared.removeAllCachedResponses()

            await Task.detached(priority: .utility) {
                CacheStorageCalculator.clearTemporaryDirectory()
            }.value

            // Reset URLCache capacities
            URLCache.shared.diskCapacity = 0
            URLCache.shared.diskCapacity = 50 * 1024 * 1024 // Reset to 50MB
            URLCache.shared.memoryCapacity = 0
            URLCache.shared.memoryCapacity = 10 * 1024 * 1024 // Reset to 10MB

            await refreshCacheSize()
        }
    }
}

struct AboutView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animateGradient = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    appHeader
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                }

                Section {
                    ForEach(features, id: \.title) { feature in
                        Label {
                            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                                Text(feature.title)
                                    .font(.subheadline)
                                    .bold()
                                Text(feature.description)
                                    .font(.caption)
                                    .foregroundStyle(.secondaryText)
                            }
                        } icon: {
                            Image(systemName: feature.icon)
                                .foregroundStyle(.tint)
                        }
                    }
                } header: {
                    Text("Key Features")
                        .textCase(nil)
                        .foregroundStyle(.secondaryText)
                }

                Section {
                    Text("Developed by \(AppConfig.developerName)")
                    Text("Published by \(AppConfig.publisherName)")
                    Text("Built with SwiftUI and FoundationModels")
                } footer: {
                    Text(AppConfig.copyright)
                        .foregroundStyle(.secondaryText)
                }
                .font(.caption)
                .foregroundStyle(.secondaryText)
            }
            .formStyle(.grouped)
            .navigationTitle("About")
#if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
#endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark") {
                        dismiss()
                    }
                }
            }
        }
        .disablesVerticalToolbar()
#if os(macOS)
        .frame(minWidth: 420, minHeight: 500)
#endif
    }

    private var appHeader: some View {
        VStack(spacing: Spacing.medium) {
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
            .accessibilityHidden(true)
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
                .foregroundStyle(.secondaryText)

            Text("Powered by Apple Intelligence")
                .font(.headline)

            Text("\(AppConfig.appName) brings the power of advanced language models to your fingertips, with a focus on privacy, performance, and ease of use.")
                .font(.subheadline)
                .foregroundStyle(.secondaryText)
                .multilineTextAlignment(.center)
        }
    }

    private var features: [(title: String, description: String, icon: String)] {
        [
            ("On-Device Processing", "Your conversations stay private with local AI processing", "lock.shield"),
            ("Smart Examples", "Get inspired with curated prompts and templates", "lightbulb"),
            ("Structured Generation", "Create recipes, stories, and more with intelligent formatting", "doc.richtext"),
            ("Adaptive Interface", "Optimized for iPhone, iPad, and Mac", "devices.2"),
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
