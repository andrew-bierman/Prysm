//
//  ChatView.swift
//  Prism
//
//  Based on Foundation-Models-Framework-Example
//

import SwiftUI
import FoundationModels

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
    @AppStorage("useCustomInstructions") private var useCustomInstructions = false
    @AppStorage("customInstructions") private var customInstructions = ""
    @FocusState private var isTextFieldFocused: Bool

    private let starterPrompts = [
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
                    TokenCountToolbarLabel(count: viewModel.session.transcript.estimatedTokenCount)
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
            // Rebuilt with the sheet open, for example by a fold: nothing is saved yet.
            if showInstructionsSheet && instructionsSnapshotOnOpen == nil {
                instructionsSnapshotOnOpen = (useCustomInstructions, customInstructions)
            }
#if os(macOS)
            isTextFieldFocused = true
#endif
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
        }
        .defaultScrollAnchor(.bottom)
    }

    /// Scrolls to new content, unless the person is reading further up.
    private func follow(_ id: String, with proxy: ScrollViewProxy, animated: Bool = true) {
        guard following.shouldScroll else { return }
        following.isAnimating = animated && !reduceMotion
        withAnimation(following.isAnimating ? .easeOut(duration: 0.3) : nil) {
            proxy.scrollTo(id, anchor: .bottom)
        }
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
                    ForEach(starterPrompts, id: \.self) { prompt in
                        Button {
                            Task {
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