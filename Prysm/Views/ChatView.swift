//
//  ChatView.swift
//  Prism
//
//  Based on Foundation-Models-Framework-Example
//

import Foundation
import SwiftUI
import FoundationModels

/// Pure token-count helper combining committed transcript tokens with in-flight streaming text.
nonisolated enum ChatTokenReadout {
    /// Estimates tokens for an in-flight streaming response (~4 UTF-8 bytes per token).
    static func estimatedStreamingTokens(for text: String?) -> Int {
        guard let text, !text.isEmpty else { return 0 }
        return max(1, (text.utf8.count + 3) / 4)
    }

    /// Returns the live token readout without double-counting once the response lands in `displayedEntries`.
    static func displayedTokenCount(
        transcriptTokens: Int,
        streamingResponseText: String?,
        lastEntryIsResponse: Bool
    ) -> Int {
        let base = max(0, transcriptTokens)
        guard !lastEntryIsResponse else { return base }
        return base + estimatedStreamingTokens(for: streamingResponseText)
    }
}

private nonisolated struct TranscriptTokenSignature: Equatable {
    let chatID: UUID
    let entryCount: Int
    let lastEntryID: String?
}

struct ChatView: View {
    @Binding var viewModel: ChatViewModel
    @Binding var messageText: String
    @Binding var showInstructionsSheet: Bool
    @Binding var showTokenCount: Bool
    @State private var following = ScrollFollowing()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showInstructionsResetAlert = false
    @State private var instructionsSnapshotOnOpen: (useCustom: Bool, text: String)?
    @State private var showDeleteChatAlert = false
    @State private var showChats = false
    @State private var cachedTranscriptTokens = 0
    @State private var cachedTokenSignature: TranscriptTokenSignature?
    @State private var isSendingStarter = false
    @State private var jumpFeedbackTrigger = 0
    @AppStorage("useCustomInstructions") private var useCustomInstructions = false
    @AppStorage("customInstructions") private var customInstructions = ""
    @FocusState private var isTextFieldFocused: Bool

    private static let starterPrompts = [
        "Explain quantum computing in simple terms",
        "Write a concise 3-step morning routine",
        "Help me brainstorm weekend project ideas"
    ]

    var body: some View {
        messagesView
        .safeAreaBar(edge: .bottom, spacing: 0) {
            ChatInputView(
                messageText: $messageText,
                isTextFieldFocused: $isTextFieldFocused
            )
            .centeredColumn()
        }
        .environment(viewModel)
        .navigationTitle(viewModel.chatTitle ?? "Chat")
#if os(iOS)
        .navigationBarTitleDisplayMode(.large)
#endif
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button("Chats", systemImage: "bubble.left.and.bubble.right") {
                    showChats = true
                }
                .help("Show saved chats")
            }

            // Isolated from action items so a text-only readout never keeps them horizontal.
            if showTokenCount {
                ToolbarItem(placement: .primaryAction) {
                    TokenCountToolbarLabel(count: liveTokenCount)
                }
                .horizontalBarOnly()
            }

#if os(iOS) && compiler(>=6.4)
            if #available(iOS 27.0, *) {
                ToolbarItem(placement: .primaryAction) {
                    instructionsButton
                }
                .highToolbarVisibilityPriority()

                ToolbarItem(placement: .topBarPinnedTrailing) {
                    newChatButton
                }

                ToolbarOverflowMenu {
                    overflowMenuItems
                }
            } else {
                legacyTrailingToolbarItems
            }
#else
            legacyTrailingToolbarItems
#endif
        }
        .sheet(isPresented: $showChats) {
            ChatsView(viewModel: viewModel)
        }
        .sheet(isPresented: $showInstructionsSheet) {
            InstructionsSheet(isPresented: $showInstructionsSheet)
        }
        .onChange(of: showInstructionsSheet) { _, isShowing in
            if isShowing {
                instructionsSnapshotOnOpen = (useCustomInstructions, customInstructions)
            } else if let snapshot = instructionsSnapshotOnOpen {
                instructionsSnapshotOnOpen = nil
                let didChange = snapshot.useCustom != useCustomInstructions || snapshot.text != customInstructions
                if InstructionChangePolicy.apply(hasChanges: didChange, to: viewModel) == .needsConfirmation {
                    showInstructionsResetAlert = true
                }
            }
        }
        .instructionChangeAlert(viewModel: viewModel, isPresented: $showInstructionsResetAlert)
        .alert("Delete Chat?", isPresented: $showDeleteChatAlert) {
            Button("Cancel", role: .cancel) { }
            Button("Delete", role: .destructive) {
                if !viewModel.deleteChat(viewModel.chatID) {
                    viewModel.errorMessage = "The chat could not be deleted. Try again."
                    viewModel.showError = true
                }
            }
        } message: {
            Text("\(viewModel.chatTitle.map { "“\($0)”" } ?? "This chat") will be deleted. This action cannot be undone.")
        }
        .alert("Error", isPresented: $viewModel.showError) {
            Button("OK") {
                viewModel.dismissError()
            }
        } message: {
            Text(viewModel.errorMessage ?? "An unknown error occurred")
        }
        .onAppear {
#if DEBUG
            if ScreenshotSeed.scene == .history {
                showChats = true
            }
#endif
            // Rebuilt with the sheet open, for example by a fold: nothing is saved yet.
            if showInstructionsSheet && instructionsSnapshotOnOpen == nil {
                instructionsSnapshotOnOpen = (useCustomInstructions, customInstructions)
            }
            refreshTranscriptTokensIfNeeded()
#if os(macOS)
            isTextFieldFocused = true
#endif
        }
        .onChange(of: showTokenCount) { _, isEnabled in
            if isEnabled {
                refreshTranscriptTokensIfNeeded()
            }
        }
        .onChange(of: currentTokenSignature) { _, _ in
            refreshTranscriptTokensIfNeeded()
        }
    }

    // MARK: - View Components

    private var newChatButton: some View {
        Button("New Chat", systemImage: "square.and.pencil", action: viewModel.startNewChat)
            .help("Start a new chat")
            .disabled(!viewModel.hasConversationHistory && !viewModel.isGenerating)
    }

    private var instructionsButton: some View {
        Button("Instructions", systemImage: useCustomInstructions ? "doc.text.fill" : "doc.text") {
            showInstructionsSheet = true
        }
        .foregroundStyle(useCustomInstructions ? Color.accentColor : Color.primary)
        .help("Customize AI behavior")
    }

    @ViewBuilder
    private var overflowMenuItems: some View {
        Button(showTokenCount ? "Hide Token Count" : "Show Token Count", systemImage: "number") {
            showTokenCount.toggle()
        }
        ShareChatLink(title: "Share Conversation", chat: canActOnConversation ? viewModel.savedChat : nil)
        Divider()
        Button("Delete Chat", systemImage: "trash", role: .destructive) {
            showDeleteChatAlert = true
        }
        .disabled(!canActOnConversation)
    }

    @ToolbarContentBuilder
    private var legacyTrailingToolbarItems: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            newChatButton
            instructionsButton
            Menu {
                overflowMenuItems
            } label: {
                Label("More", systemImage: "ellipsis")
            }
        }
    }

    private var messagesView: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: Spacing.medium) {
                    if !viewModel.hasConversationHistory && !viewModel.isLoading && viewModel.streamingResponseText == nil {
                        emptyStateView
                    }

                    ForEach(viewModel.displayedEntries) { entry in
                        TranscriptEntryView(entry: entry)
                            .id(entry.id)
                    }

                    if viewModel.isLoading,
                       let streamingText = viewModel.streamingResponseText,
                       !streamingText.isEmpty,
                       !lastTranscriptEntryIsResponse {
                        MessageBubbleView(
                            message: ChatMessage(content: streamingText, isFromUser: false, timestamp: nil),
                            isStreaming: true
                        )
                        .id("streaming")
                    } else if viewModel.isLoading && !viewModel.isSummarizing && !viewModel.isApplyingWindow {
                        HStack(spacing: Spacing.small) {
                            ProgressView()
                                .scaleEffect(0.8)
                            Text("Thinking...")
                                .font(.caption)
                                .foregroundStyle(.secondaryText)
                            Spacer()
                        }
                        .padding(.horizontal)
                        .id("loading")
                    }

                    if viewModel.isSummarizing {
                        HStack {
                            ProgressView()
                                .scaleEffect(0.8)
                            Text("Summarizing conversation...")
                                .font(.caption)
                                .foregroundStyle(.secondaryText)
                            Spacer()
                        }
                        .padding(.horizontal)
                        .id("summarizing")
                    }

                    if viewModel.isApplyingWindow {
                        HStack {
                            ProgressView()
                                .scaleEffect(0.8)
                            Text("Optimizing conversation history...")
                                .font(.caption)
                                .foregroundStyle(.secondaryText)
                            Spacer()
                        }
                        .padding(.horizontal)
                        .id("windowing")
                    }
                }
                .padding(.vertical)
                .centeredColumn()
            }
#if os(iOS)
            .scrollDismissesKeyboard(.interactively)
#endif
            .onScrollGeometryChange(for: ScrollFollowing.Position.self) { geometry in
                ScrollFollowing.Position(
                    // The visible rectangle includes what is behind the composer and the
                    // keyboard. The container size does not.
                    visibleEnd: geometry.visibleRect.maxY - geometry.contentInsets.bottom,
                    contentHeight: geometry.contentSize.height,
                    containerHeight: geometry.containerSize.height
                )
            } action: { old, new in
                following.update(from: old, to: new)
            }
            .onScrollPhaseChange { _, phase in
                switch phase {
                case .tracking, .interacting, .decelerating:
                    following.isBeingScrolled = true
                    following.isAnimating = false
                case .idle:
                    following.isBeingScrolled = false
                    following.isAnimating = false
                default:
                    following.isBeingScrolled = false
                }
            }
            .onChange(of: viewModel.displayedEntries.count) { _, _ in
                if let lastEntry = viewModel.displayedEntries.last {
                    follow(lastEntry.id, with: proxy)
                }
            }
            .onChange(of: viewModel.chatID) { _, _ in
                following.resume()
                if let lastEntry = viewModel.displayedEntries.last {
                    proxy.scrollTo(lastEntry.id, anchor: .bottom)
                }
            }
            .onChange(of: viewModel.streamingResponseText) { _, newValue in
                if let newValue, !newValue.isEmpty {
                    follow("streaming", with: proxy, animated: false)
                }
            }
            .onChange(of: viewModel.isLoading) { _, isLoading in
                if isLoading {
                    // The person has just sent a message
                    following.resume()
                    follow("loading", with: proxy)
                }
            }
            .onChange(of: viewModel.isSummarizing) { _, isSummarizing in
                if isSummarizing {
                    follow("summarizing", with: proxy)
                }
            }
            .onChange(of: viewModel.isApplyingWindow) { _, isApplyingWindow in
                if isApplyingWindow {
                    follow("windowing", with: proxy)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if following.showsJumpToBottom && (viewModel.hasConversationHistory || viewModel.isGenerating) {
                    Button {
                        jumpFeedbackTrigger += 1
                        following.jumpToBottom()
                        if let target = latestScrollAnchorID {
                            follow(target, with: proxy)
                        }
                    } label: {
                        HStack(spacing: Spacing.xSmall) {
                            if viewModel.isGenerating {
                                Text("New")
                                    .font(.caption.weight(.semibold))
                            }
                            Image(systemName: "arrow.down")
                                .font(.subheadline.weight(.semibold))
                        }
                        .foregroundStyle(viewModel.isGenerating ? Color.accentColor : Color.primary)
                        .padding(.horizontal, viewModel.isGenerating ? Spacing.medium : Spacing.small)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Capsule())
                        .prysmGlassSurface(
                            cornerRadius: CornerRadius.pill,
                            interactive: true,
                            tint: viewModel.isGenerating ? .accentColor : nil
                        )
                    }
                    .buttonStyle(.plain)
                    .sensoryFeedback(.selection, trigger: jumpFeedbackTrigger)
                    .accessibilityLabel(viewModel.isGenerating ? "Jump to latest message" : "Scroll to bottom")
                    .accessibilityHint("Scrolls to the end of the conversation and resumes auto-scroll")
                    .help(viewModel.isGenerating ? "Jump to latest message" : "Scroll to bottom")
                    .padding(.trailing, Spacing.large)
                    .padding(.bottom, Spacing.medium)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.9)))
                }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: following.showsJumpToBottom)
        }
        .defaultScrollAnchor(.bottom)
    }

    private var latestScrollAnchorID: String? {
        if viewModel.isApplyingWindow { return "windowing" }
        if viewModel.isSummarizing { return "summarizing" }
        if viewModel.isLoading,
           let streamingText = viewModel.streamingResponseText,
           !streamingText.isEmpty,
           !lastTranscriptEntryIsResponse {
            return "streaming"
        }
        if viewModel.isLoading { return "loading" }
        return viewModel.displayedEntries.last?.id
    }

    /// Scrolls to new content, unless the person is reading further up.
    private func follow(_ id: String, with proxy: ScrollViewProxy, animated: Bool = true) {
        guard following.shouldScroll else { return }
        let shouldAnimate = animated && !reduceMotion
        following.isAnimating = shouldAnimate
        if shouldAnimate {
            withAnimation(.easeOut(duration: 0.3)) {
                proxy.scrollTo(id, anchor: .bottom)
            }
        } else {
            proxy.scrollTo(id, anchor: .bottom)
        }
    }

    private var currentTokenSignature: TranscriptTokenSignature {
        TranscriptTokenSignature(
            chatID: viewModel.chatID,
            entryCount: viewModel.displayedEntries.count,
            lastEntryID: viewModel.displayedEntries.last?.id
        )
    }

    private var liveTokenCount: Int {
        let signature = currentTokenSignature
        let baseTokens = cachedTokenSignature == signature
            ? cachedTranscriptTokens
            : viewModel.session.transcript.estimatedTokenCount
        return ChatTokenReadout.displayedTokenCount(
            transcriptTokens: baseTokens,
            streamingResponseText: viewModel.isLoading ? viewModel.streamingResponseText : nil,
            lastEntryIsResponse: lastTranscriptEntryIsResponse
        )
    }

    private func refreshTranscriptTokensIfNeeded() {
        guard showTokenCount else { return }
        let signature = currentTokenSignature
        guard cachedTokenSignature != signature else { return }
        cachedTranscriptTokens = viewModel.session.transcript.estimatedTokenCount
        cachedTokenSignature = signature
    }

    /// Sharing and deleting need a conversation that is not mid-generation.
    private var canActOnConversation: Bool {
        viewModel.hasConversationHistory && !viewModel.isGenerating
    }

    private var lastTranscriptEntryIsResponse: Bool {
        if case .response = viewModel.displayedEntries.last {
            return true
        }
        return false
    }

    private var emptyStateView: some View {
        TwoColumnReflow(spacing: Spacing.large) {
            VStack(spacing: Spacing.large) {
                Image(systemName: "sparkles")
                    .font(.system(size: 48))
                    .foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)

                VStack(spacing: Spacing.xSmall) {
                    Text(AppConfig.appName)
                        .font(.title2)
                        .bold()

                    Text("Ask anything — all responses run on-device.")
                        .font(.subheadline)
                        .foregroundStyle(.secondaryText)
                        .multilineTextAlignment(.center)
                }

                if case .unavailable(let reason) = viewModel.availability {
                    Text(ModelUnavailabilityReason(reason).descriptionText)
                        .font(.callout)
                        .multilineTextAlignment(.center)
                        .padding()
                        .prysmGlassSurface(cornerRadius: CornerRadius.medium)
                }
            }
            .reflowColumn(.leading)

            PrysmGlassContainer(spacing: Spacing.small) {
                VStack(spacing: Spacing.small) {
                    ForEach(Self.starterPrompts, id: \.self) { prompt in
                        Button {
                            guard !isSendingStarter && !viewModel.isGenerating else { return }
                            isSendingStarter = true
                            Task { @MainActor in
                                defer { isSendingStarter = false }
                                let wasHandled = await viewModel.sendMessage(prompt)
                                // Keep an unanswered prompt for retry, unless something has been typed meanwhile.
                                if !wasHandled && messageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                    messageText = prompt
                                }
                            }
                        } label: {
                            HStack {
                                Text(prompt)
                                    .font(.subheadline)
                                    .multilineTextAlignment(.leading)
                                Spacer()
                                Image(systemName: "arrow.up.circle")
                                    .foregroundStyle(.secondaryText)
                                    .accessibilityHidden(true)
                            }
                            .padding()
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(RoundedRectangle(cornerRadius: CornerRadius.medium, style: .continuous))
                            .prysmGlassSurface(cornerRadius: CornerRadius.medium, interactive: true)
                        }
                        .buttonStyle(.plain)
                        .disabled(isSendingStarter || viewModel.isGenerating)
                        .contentShape(RoundedRectangle(cornerRadius: CornerRadius.medium, style: .continuous))
                    }
                }
            }
            .frame(maxWidth: AdaptiveLayout.controlWidth)
            .reflowColumn(.trailing)
        }
        .padding(.top, Spacing.xxLarge)
        .padding(.horizontal)
    }
}

/// Shares a saved chat. Disabled without one.
struct ShareChatLink: View {
    let title: LocalizedStringKey
    let chat: StoredChat?

    var body: some View {
        if let chat {
            ShareLink(item: ConversationExport(chat: chat), preview: SharePreview(chat.title)) {
                label
            }
        } else {
            Button(action: {}) { label }
                .disabled(true)
        }
    }

    private var label: some View {
        Label(title, systemImage: "square.and.arrow.up")
    }
}

private struct TokenCountToolbarLabel: View {
    let count: Int

    var body: some View {
        Text("\(count) tokens")
            .font(.caption)
            .monospacedDigit()
            .foregroundStyle(.secondaryText)
            .accessibilityLabel("\(count) tokens used")
    }
}

#Preview {
    NavigationStack {
        ChatView(
            viewModel: .constant(ChatViewModel()),
            messageText: .constant(""),
            showInstructionsSheet: .constant(false),
            showTokenCount: .constant(false)
        )
    }
    .environment(SheetDrafts())
}