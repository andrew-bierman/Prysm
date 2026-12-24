# Architecture

Prysm uses an `@Observable` MVVM structure built on SwiftUI and Apple's `FoundationModels` framework.

## Project Structure

```text
Prysm/
├── Prysm/                          # Main app target
│   ├── PrysmApp.swift              # App entry point and appearance wiring
│   ├── Constants/
│   │   ├── AppConfig.swift         # App configuration and branding
│   │   └── Spacing.swift           # Design system constants
│   ├── Models/
│   │   ├── ChatMessage.swift       # Chat message model
│   │   ├── ConversationSeed.swift  # Debug-only seeded conversation for UI tests
│   │   ├── ConversationSummary.swift # @Generable conversation summary
│   │   ├── DataModels.swift        # @Generable structured output models
│   │   ├── ExampleType.swift       # Example categories enum
│   │   ├── FoundationModelsError.swift # Error handling
│   │   ├── NavigationCoordinator.swift # Navigation state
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
│   │       ├── ChatInputView.swift # Message input field
│   │       └── MessageBubbleView.swift # Message bubbles
│   ├── Extensions/
│   │   ├── Color+Extensions.swift  # Color utilities
│   │   └── Transcript+TokenCounting.swift # Token estimation
│   └── Utilities/
│       └── IconGenerator.swift     # Icon generation utility
├── PrysmTests/                     # Unit tests
│   ├── ChatViewModelTests.swift
│   ├── ContentViewModelTests.swift
│   ├── PrysmTests.swift
│   ├── SettingsTests.swift
│   └── UIComponentTests.swift
├── PrysmUITests/                   # UI tests
│   ├── ChatAvailabilityUITests.swift
│   ├── ConversationUITests.swift
│   ├── MainFlowsUITests.swift
│   ├── PrysmUITests.swift
│   └── PrysmUITestsLaunchTests.swift
└── Scripts/                        # Asset & project utility scripts
```

## Key Components

- **State Management**: `ChatViewModel` and `ContentViewModel` use `@Observable` and drive SwiftUI views without Combine boilerplate.
- **Session & Context**: `ChatViewModel` manages a `LanguageModelSession`, streams responses, applies a token-budget sliding window (`Transcript+TokenCounting`), and summarizes context when the window is exceeded.
- **Structured Output**: `DataModels.swift` defines `@Generable` types for recipes, book recommendations, travel plans, stories, business ideas, emails, and product reviews.
- **Platform Navigation**: `AdaptiveNavigationView` uses `TabView` on compact iOS and `NavigationSplitView` on regular-width iPadOS and macOS.

## Testing

Run tests in Xcode with `⌘U`:

- `ChatViewModelTests` — Session state, custom instructions, sliding window, and error handling
- `ContentViewModelTests` — Structured `@Generable` output models
- `SettingsTests` — Configuration, appearance mapping, cache storage, and persistence
- `UIComponentTests` — Design constants, navigation observation, and Markdown rendering
- `PrysmTests` & `PrysmUITests` — App-level and UI launch checks

### Seeded conversations in UI tests

The on-device model is unavailable on CI simulators, so UI tests cannot produce a real response. Launching a Debug build with `-uiTestSeedConversation` starts the chat with the fixed transcript in `ConversationSeed`, which `ConversationUITests` uses to cover flows that need existing messages: rendering, Clear Chat confirmation, clearing from Settings, and changing instructions mid-conversation.
