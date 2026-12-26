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
│   │   ├── ChatMessage.swift       # Chat message model
│   │   ├── ConversationDisplay.swift # Displayed entries and recent-turn selection
│   │   ├── ConversationSeed.swift  # Debug-only seeded conversation for UI tests
│   │   ├── ConversationStore.swift # Saves the current conversation on device
│   │   ├── ConversationSummary.swift # @Generable conversation summary
│   │   ├── DataModels.swift        # @Generable structured output models
│   │   ├── ExampleType.swift       # Example categories enum
│   │   ├── FoundationModelsError.swift # Error handling
│   │   ├── GenerationLimits.swift  # Settings values the model accepts
│   │   ├── ModelService.swift      # The only code that calls the on-device model
│   │   ├── ModelUnavailabilityReason.swift # Explains an unavailable model
│   │   ├── NavigationCoordinator.swift # Navigation state
│   │   ├── ScriptedModelService.swift # Debug-only stand-in for the model, for tests
│   │   ├── SheetDrafts.swift       # Unsaved sheet text that survives a fold
│   │   └── TabSelection.swift      # Tab navigation enum
│   ├── ViewModels/
│   │   ├── ChatViewModel.swift     # Chat session, streaming, sliding window
│   │   └── ContentViewModel.swift  # Structured content generation
│   ├── Views/
│   │   ├── AdaptiveNavigationView.swift # Platform-adaptive navigation
│   │   ├── AssistantView.swift     # Assistant configuration hub
│   │   ├── ChatView.swift          # Main chat interface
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
│   │       └── MessageBubbleView.swift # Message bubbles
│   ├── Extensions/
│   │   ├── Color+Extensions.swift  # Color utilities
│   │   └── Transcript+TokenCounting.swift # Token estimation
│   └── Utilities/
│       └── IconGenerator.swift     # Icon generation utility
├── PrysmTests/                     # Unit tests
│   ├── AdaptiveLayoutTests.swift
│   ├── ChatGenerationTests.swift
│   ├── ChatViewModelTests.swift
│   ├── ContentViewModelTests.swift
│   ├── ConversationPersistenceTests.swift
│   ├── ConversationStoreTests.swift
│   ├── PrysmTests.swift
│   ├── SettingsTests.swift
│   ├── SheetDraftsTests.swift
│   └── UIComponentTests.swift
├── PrysmUITests/                   # UI tests
│   ├── ChatAvailabilityUITests.swift
│   ├── ConversationPersistenceUITests.swift
│   ├── ConversationUITests.swift
│   ├── FoldUITests.swift
│   ├── GenerationUITests.swift
│   ├── MainFlowsUITests.swift
│   ├── NativeLayoutUITests.swift
│   ├── PrysmUITests.swift
│   ├── PrysmUITestsLaunchTests.swift
│   └── RegularWidthUITests.swift
└── Scripts/                        # Asset & project utility scripts
```

## Key Components

- **State Management**: `ChatViewModel` and `ContentViewModel` use `@Observable` and drive SwiftUI views without Combine boilerplate.
- **Session & Context**: `ChatViewModel` manages a `ModelSession`, streams responses, owns the task that answers a message so it can be stopped, applies a token-budget sliding window (`Transcript+TokenCounting`), and summarizes context when the window is exceeded.
- **Persistence**: `ConversationStore` keeps the one current conversation in `Application Support/Conversation/conversation.json`, in a directory excluded from backups. `AdaptiveNavigationView` restores it on appear, `ChatViewModel` saves after each answered message, and clearing the chat, refreshing the session, or changing instructions deletes it. The whole chat is shown again, but only recent turns that fit the token budget go back into the model session. With several windows open, one window owns the saved chat at a time; another can take over once the owner closes.
- **Model Access**: `ModelService` is the only code that calls `SystemLanguageModel` or creates a `LanguageModelSession`. `PrysmApp` makes one service and passes it down. `LiveModelService` wraps Apple's model and maps its errors to `ModelError`.
- **Structured Output**: `DataModels.swift` defines `@Generable` types for recipes, book recommendations, travel plans, stories, business ideas, emails, and product reviews.
- **Platform Navigation**: `AdaptiveNavigationView` uses `TabView` on compact iOS and `NavigationSplitView` on regular-width iPadOS and macOS. The ⌘1–⌘4 section shortcuts live in a `CommandMenu("Go")` in `PrysmApp`.
- **Adaptive Layout**: Layout follows the offered width, so iPhone Duo, iPad, Split View and resized windows need no device checks. `AdaptiveNavigationView` rebuilds its screens when it switches containers, so state that has to survive a fold (section, chat draft, segments, the Settings path, and the unsaved sheet text in `SheetDrafts`) is owned there. `AdaptiveLayout.swift` has the shared pieces: `TwoColumnReflow` for the empty chat and onboarding, `.centeredColumn()` for the chat column, and `.readableFormWidth()` for the main `Form` and `List` screens.
- **Native UI**: Screens use system containers and controls only. See the Native SwiftUI rule in [AGENTS.md](../AGENTS.md).

## Testing

Run tests in Xcode with `⌘U`:

- `ChatGenerationTests` — Sending, trimming, overflow recovery, errors, and stopping, with a scripted model
- `ChatViewModelTests` — Session state, custom instructions, sliding window, and error handling
- `ContentViewModelTests` — Structured `@Generable` output models
- `AdaptiveLayoutTests` — Width decisions and two-column frames
- `ConversationStoreTests` — Saving, loading, and deleting the conversation file
- `ConversationPersistenceTests` — Restoring, saving, and clearing through `ChatViewModel`
- `SettingsTests` — Configuration, appearance mapping, cache storage, and persistence
- `UIComponentTests` — Design constants, navigation observation, and Markdown rendering
- `PrysmTests` & `PrysmUITests` — App-level and UI launch checks

### Scripted model

CI has no on-device model, so tests that need answers use `ScriptedModelService`. UI tests choose a script with the launch argument `-uiTestModel`; it exists only in Debug builds:

- `reply` streams an answer that quotes the prompt and says how many earlier messages the session held.
- `hold` streams three chunks, then waits until stopped. `silent` waits before any text.
- `fail-once` and `overflow-once` fail the first message, then behave as `reply`.

Only inference is replaced. The scripts say nothing about answer quality, speed, guardrails, or how Apple's framework leaves a transcript after an error; check those on a device.

### UI tests in CI

CI splits `PrysmUITests` into parallel jobs. "iPhone A" runs `MainFlowsUITests`, "iPad" runs `RegularWidthUITests`, and "iPhone B" runs every class the other two do not name, so a new class runs without changing the workflow. Put tests that need the split view in `RegularWidthUITests`; they fail on an iPhone.

`FoldUITests` folds and unfolds iPhone Duo through `XCUIHinge`. CI builds with Xcode 26, which has no such API, so run it locally with a current Xcode 27 and an iPhone Duo simulator.

### Seeded conversations in UI tests

The on-device model is unavailable on CI simulators, so UI tests cannot produce a real response. Launching a Debug build with `-uiTestSeedConversation` starts the chat with the fixed transcript in `ConversationSeed`, which `ConversationUITests` uses to cover flows that need existing messages: rendering, Clear Chat confirmation, clearing from Settings, and changing instructions mid-conversation.

### Conversation storage in UI tests

Debug builds also accept `-uiTestConversationStore <memory|disk>`. `memory` saves nothing. `disk` saves to `ui-test-conversation.json`, separate from the user's chat, so `ConversationPersistenceUITests` can relaunch the app and check what was restored. A seeded launch saves nothing unless `disk` is passed; an unseeded launch without the argument uses the normal file.
