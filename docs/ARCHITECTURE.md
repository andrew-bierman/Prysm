# Architecture

Prysm uses an `@Observable` MVVM structure built on SwiftUI and Apple's `FoundationModels` framework.

## Project Structure

```text
Prysm/
├── AGENTS.md                       # Build, test and UI rules for contributors and agents
├── Prysm/                          # Main app target
│   ├── PrysmApp.swift              # App entry point and appearance wiring
│   ├── Constants/
│   │   ├── AppConfig.swift         # App configuration and branding
│   │   └── Spacing.swift           # Design system constants
│   ├── Models/
│   │   ├── ChatAnnouncement.swift  # What VoiceOver says when an answer ends
│   │   ├── ChatDaySection.swift    # Chats grouped by day for the list
│   │   ├── ChatLibrary.swift       # Saved chats shared by all windows
│   │   ├── ChatMessage.swift       # Chat message model
│   │   ├── ConversationExport.swift # A chat as a Markdown file or plain text
│   │   ├── ConversationDisplay.swift # Displayed entries and recent-turn selection
│   │   ├── ConversationSeed.swift  # Debug-only seeded conversation for UI tests
│   │   ├── ConversationStore.swift # Reads and writes saved chat files
│   │   ├── ConversationSummary.swift # @Generable conversation summary
│   │   ├── DataModels.swift        # @Generable structured output models
│   │   ├── ExampleType.swift       # Example categories enum
│   │   ├── FoundationModelsError.swift # Error handling
│   │   ├── GenerationLimits.swift  # Settings values the model accepts
│   │   ├── InstructionsDraft.swift # Editable copy of custom instructions until saved
│   │   ├── MarkdownBlock.swift     # Splits a message into headings, lists, code and text
│   │   ├── ModelService.swift      # The only code that calls the on-device model
│   │   ├── ModelUnavailabilityReason.swift # Explains an unavailable model
│   │   ├── NavigationCoordinator.swift # Navigation state
│   │   ├── ScriptedModelService.swift # Debug-only stand-in for the model, for tests
│   │   ├── ScrollFollowing.swift   # Whether the chat follows new text
│   │   ├── SettingsReset.swift     # Defaults restored by Reset All Settings
│   │   ├── SheetDrafts.swift       # Unsaved sheet text that survives a fold
│   │   └── TabSelection.swift      # Tab navigation enum
│   ├── ViewModels/
│   │   ├── ChatViewModel.swift     # Chat session, streaming, sliding window
│   │   └── ContentViewModel.swift  # Structured content generation
│   ├── Views/
│   │   ├── AdaptiveNavigationView.swift # Platform-adaptive navigation
│   │   ├── AssistantView.swift     # Assistant configuration hub
│   │   ├── ChatCommands.swift      # Menu commands for the front window
│   │   ├── ChatView.swift          # Main chat interface
│   │   ├── ChatsView.swift         # Saved chats: open, search, rename, delete
│   │   ├── ExamplesView.swift      # Examples showcase
│   │   ├── GenerationOptionsView.swift # Model parameters
│   │   ├── InstructionsSheet.swift # Custom instructions
│   │   ├── LanguagesView.swift     # Language/model selection
│   │   ├── ModelView.swift         # Model configuration hub
│   │   ├── ModelUnavailableView.swift # Unavailability state view
│   │   ├── SettingsView.swift      # App settings
│   │   ├── SidebarView.swift       # macOS/iPad sidebar
│   │   ├── TranscriptEntryView.swift # Message & Markdown display
│   │   ├── WelcomeView.swift       # Onboarding flow
│   │   └── Components/
│   │       ├── AdaptiveLayout.swift # Two-column reflow and readable widths
│   │       ├── ChatInputView.swift # Message input field
│   │       ├── InstructionChangeAlert.swift # Confirmation for instruction changes
│   │       └── MessageBubbleView.swift # Message bubbles
│   ├── Extensions/
│   │   ├── Color+Extensions.swift  # Color utilities
│   │   ├── ReadableStyles.swift    # Text styles that meet contrast requirements
│   │   └── Transcript+TokenCounting.swift # Token estimation
│   └── Utilities/
│       └── Pasteboard.swift        # Copying text on every platform
├── PrysmTests/                     # Unit tests
│   ├── AdaptiveLayoutTests.swift
│   ├── ChatAnnouncementTests.swift
│   ├── ChatGenerationTests.swift
│   ├── ChatLibraryTests.swift
│   ├── ChatViewModelTests.swift
│   ├── ContentViewModelTests.swift
│   ├── ConversationDisplayTests.swift
│   ├── ConversationExportTests.swift
│   ├── ConversationPersistenceTests.swift
│   ├── ConversationSeedTests.swift
│   ├── ConversationStoreTests.swift
│   ├── FoundationModelsErrorTests.swift
│   ├── GenerationLimitsTests.swift
│   ├── InstructionsChangeTests.swift
│   ├── MarkdownBlockTests.swift
│   ├── ModelEdgeCaseTests.swift
│   ├── ModelsTabTests.swift
│   ├── NavigationCoordinatorTests.swift
│   ├── PrysmTests.swift
│   ├── SettingsResetTests.swift
│   ├── SettingsTests.swift
│   ├── SheetDraftsTests.swift
│   ├── TokenCountingTests.swift
│   └── UIComponentTests.swift
├── PrysmUITests/                   # UI tests
│   ├── AccessibilityAudit.swift    # The audit shared by the accessibility tests
│   ├── AccessibilityUITests.swift
│   ├── ChatAvailabilityUITests.swift
│   ├── ConversationPersistenceUITests.swift
│   ├── ConversationUITests.swift
│   ├── FoldUITests.swift
│   ├── GenerationUITests.swift
│   ├── MacUITests.swift            # The main flows on a Mac
│   ├── MainFlowsUITests.swift
│   ├── NativeLayoutUITests.swift
│   ├── PrysmUITests.swift
│   ├── PrysmUITestsLaunchTests.swift
│   ├── ReadingPositionUITests.swift
│   ├── RegularWidthUITests.swift
│   ├── SavedChatsUITests.swift
│   └── SecondaryScreensAccessibilityUITests.swift
└── Scripts/                        # Asset & project utility scripts
```

## Key Components

- **State Management**: `ChatViewModel` and `ContentViewModel` use `@Observable` and drive SwiftUI views without Combine boilerplate.
- **Session & Context**: `ChatViewModel` manages a `ModelSession`, streams responses, owns the task that answers a message so it can be stopped, applies a token-budget sliding window (`Transcript+TokenCounting`), and summarizes context when the window is exceeded.
- **Persistence**: `ConversationStore` keeps each chat in its own file, `Application Support/Conversation/chats/<id>.json`, in a directory excluded from backups. There is no index file, and a file that cannot be read is left alone. The single `conversation.json` of earlier versions is imported once and removed after the copy has been read back. `ChatLibrary` holds the list for all windows, and `ChatViewModel` saves after each answered or stopped message. A chat is shown in full, but only recent turns that fit the token budget go back into the model session.
- **Windows**: A chat belongs to the window that has it open, and other windows cannot open, change or delete it on its own. Closing the window frees it. Delete All Chats closes every open chat. Each window has its own `NavigationCoordinator`, and menu commands reach the front window through focused scene values.
- **Model Access**: `ModelService` is the only code that calls `SystemLanguageModel` or creates a `LanguageModelSession`. `PrysmApp` makes one service and passes it down. `LiveModelService` wraps Apple's model and maps its errors to `ModelError`.
- **Structured Output**: `DataModels.swift` defines `@Generable` types for recipes, book recommendations, travel plans, stories, business ideas, emails, and product reviews.
- **Platform Navigation**: `AdaptiveNavigationView` uses `TabView` on compact iOS and `NavigationSplitView` on regular-width iPadOS and macOS. The ⌘1–⌘4 section shortcuts and ⇧⌘N for a new chat live in `ChatCommands`.
- **Adaptive Layout**: Layout follows the offered width, so iPhone Duo, iPad, Split View and resized windows need no device checks. `AdaptiveNavigationView` rebuilds its screens when it switches containers, so state that has to survive a fold (section, chat draft, segments, the Settings path, and the unsaved sheet text in `SheetDrafts`) is owned there. `AdaptiveLayout.swift` has the shared pieces: `TwoColumnReflow` for the empty chat and onboarding, `.centeredColumn()` for the chat column, and `.readableFormWidth()` for the main `Form` and `List` screens.
- **Native UI**: Screens use system containers and controls only. See the Native SwiftUI rule in [AGENTS.md](../AGENTS.md).

## Testing

Run tests in Xcode with `⌘U`:

- `ChatGenerationTests` — Sending, trimming, overflow recovery, errors, and stopping, with a scripted model
- `ChatAnnouncementTests` — VoiceOver announcements and when the chat follows new text
- `ConversationExportTests` — The shared Markdown file, plain text and file name
- `MarkdownBlockTests` — Headings, lists, code and tables, and answers that are still arriving
- `ChatLibraryTests` — Loading, search, window ownership, renaming, and deleting saved chats
- `ChatViewModelTests` — Session state, custom instructions, sliding window, and error handling
- `ContentViewModelTests` — Structured `@Generable` output models
- `AdaptiveLayoutTests` — Width decisions and two-column frames
- `ConversationStoreTests` — Saving, loading, importing, and deleting chat files
- `ConversationPersistenceTests` — Restoring, saving, and switching chats through `ChatViewModel`
- `ConversationDisplayTests` — Archived entries merged with live transcript, and recent turns within budget
- `ConversationSeedTests` — Seeded conversation launch argument and UI test store selection
- `FoundationModelsErrorTests` — Error descriptions and `GenerationError`/`ToolCallError` formatting
- `GenerationLimitsTests` — Clamping saved settings and ranges from the context size
- `InstructionsChangeTests` — Instruction change confirmation, reset snapshots, and the instructions draft
- `ModelEdgeCaseTests` — Markdown fence edge cases, scroll following, day sections, stored titles, and draft round-trip
- `ModelsTabTests` — Model availability states and unavailable guidance wording
- `NavigationCoordinatorTests` — Tab and split-view selection, restoration, and per-window independence
- `SettingsResetTests` — Reset keys and defaults for Reset All Settings
- `SettingsTests` — Configuration, appearance mapping, cache storage, and persistence
- `SheetDraftsTests` — Unsaved sheet text that survives a fold
- `TokenCountingTests` — Token estimates, limit checks, and entries within budget
- `UIComponentTests` — Design constants, navigation observation, and Markdown rendering
- `PrysmTests` & `PrysmUITests` — App-level and UI launch checks

### Scripted model

CI has no on-device model, so tests that need answers use `ScriptedModelService`. UI tests choose a script with the launch argument `-uiTestModel`; it exists only in Debug builds:

- `reply` streams an answer that quotes the prompt and says how many earlier messages the session held.
- `hold` streams three chunks, then waits until stopped. `silent` waits before any text. `endless` adds paragraphs until stopped.
- `fail-once` and `overflow-once` fail the first message, then behave as `reply`.

Only inference is replaced. The scripts say nothing about answer quality, speed, guardrails, or how Apple's framework leaves a transcript after an error; check those on a device.

### UI tests in CI

CI splits `PrysmUITests` into parallel jobs. "iPhone A" runs `MainFlowsUITests` and `ReadingPositionUITests`, "iPad" runs `RegularWidthUITests`, "iPhone C" runs `SavedChatsUITests` and `AccessibilityUITests`, "iPhone D" runs `SecondaryScreensAccessibilityUITests`, and "iPhone B" runs every class the others do not name, so a new class runs without changing the workflow. Put tests that need the split view in `RegularWidthUITests`; they fail on an iPhone.

"Mac" runs `MacUITests` and the few tests of other classes that also work on a Mac. The rest look for tab bars and navigation bars, which a Mac does not have, and read plain text as a label where a Mac has a value.

`FoldUITests` folds and unfolds iPhone Duo through `XCUIHinge`. CI builds with Xcode 26, which has no such API, so run it locally with a current Xcode 27 and an iPhone Duo simulator.

### Seeded conversations in UI tests

The on-device model is unavailable on CI simulators, so UI tests cannot produce a real response. Launching a Debug build with `-uiTestSeedConversation` starts the chat with the fixed transcript in `ConversationSeed`, which `ConversationUITests` uses to cover flows that need existing messages: rendering, Delete Chat confirmation, deleting all chats from Settings, and changing instructions mid-conversation.

### Conversation storage in UI tests

Debug builds also accept `-uiTestConversationStore <memory|disk>`. `memory` keeps chats only until the app quits. `disk` saves to `Application Support/UITestConversation`, separate from the user's chats, so `ConversationPersistenceUITests` and `SavedChatsUITests` can relaunch the app and check what was restored. Add `-uiTestEmptyConversationStore` to a test's first `disk` launch so that it starts without chats from an earlier test. A seeded launch keeps chats in memory unless `disk` is passed; an unseeded launch without the argument uses the user's chats.
