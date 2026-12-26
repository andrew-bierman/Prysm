---
title: "Prysm: Saved Chats, Stop, and Proof of Generation - Plan"
type: feat
date: 2026-12-25
artifact_contract: ce-unified-plan/v1
product_contract_source: ce-plan-bootstrap
execution: code
---

# Prysm: Saved Chats, Stop, and Proof of Generation - Plan

## Goal Capsule

- **Objective:** A person can keep many chats, find one again, stop an answer they do not want, and read and hear the app at the text size they chose.
- **Means:** One seam in front of Apple's model (KTD1), a chat library with one file per chat (KTD4), and Stop owned by the view model (KTD3).
- **Authority hierarchy:** R1-R17 win on behavior, KTD1-KTD7 on mechanism, `AGENTS.md` on native SwiftUI.
- **Stop conditions:** Stop and report if a change could lose a saved chat or needs an entitlement, signing, store or account access.
- **Execution profile:** Four PRs. PR1 stands alone; PR2 to PR4 are a stack.
- **Finisher:** `ce-work` implements and runs `ce-code-review` on each PR. Merge PR1 when clean and green: it touches no path that `testflight.yml` watches. Do NOT merge PR2, PR3 or PR4. Merging a change under `Prysm/`, `Prysm.xcodeproj` or `Scripts/` uploads a TestFlight build, so leave them open, reviewed and green for the owner's yes.

---

## Product Contract

### Summary

Add saved chats with search, a Stop button, honest limits and accessible text, tested through the real interface with a scripted model.

### Problem Frame

Everything below was read at `4e3e79c`, the head of `main`, which includes PR #87.

- **One chat, no Stop.** `ConversationStore.shared` writes one `conversation.json`, and `ChatViewModel.refreshSession` deletes it, so "Start New Chat" in `InstructionChangeAlert` destroys the old chat. Nothing in `ChatInputView` cancels a send.
- **Generation is unproven.** UI tests start from a finished transcript (`ConversationSeed`) or without a usable model; none sends a message and gets a reply. Streaming, cancel, overflow recovery and save-after-answer have no coverage, because `ChatViewModel` builds `LanguageModelSession` itself in eleven places.
- **CI is nearly full.** The UI job took 23 and 27 minutes in two recent green runs, against a limit of 30. It uses only an iPhone, so the split view has no UI test. `ci.yml` runs only for pull requests into `main`, so stacked PRs get no checks.
- **Wrong limits.** `GenerationOptionsView` offers temperature 0 to 2, but Apple requires 0 to 1. It offers a context window up to 16384 tokens whatever the model supports, so history may never be trimmed before the model fails.
- **Text size is overridden.** `AppAppearanceSettings.dynamicTypeSize` forces `.medium` by default, so the system size, including accessibility sizes, is ignored.
- **Feedback misleads.** Ratings say "Positive feedback submitted", but `submitFeedback` discards the data. Bubbles do not tell VoiceOver who is speaking, and white on the accent color is weak for orange and green.

### Requirements

- R1. New Chat, and Start New Chat after changing instructions, keep the previous chat.
- R2. All saved chats are listed, newest first, with title and date, and any can be opened.
- R3. Search finds chats by title and by message text, ignoring case and accents.
- R4. A person can rename a chat, delete it, or delete all chats. Every delete asks first.
- R5. The chat saved by today's version appears in the list after updating, with every message.
- R6. Relaunch returns to the chat that was open, or to an empty chat if that was open.
- R7. An unreadable chat file is left on disk and never affects other chats.
- R8. A chat open in one window cannot be changed or overwritten from another.
- R9. While Prysm is answering, Send becomes Stop. Stopping keeps text already written as the answer, or returns the message to the composer if there was none.
- R10. Opening another chat, New Chat or Delete during an answer never puts text into the wrong chat.
- R11. Temperature, answer length and context window only take values the model accepts, even if saved earlier.
- R12. An unavailable model is explained in the same plain words everywhere.
- R13. Text follows the system size unless the person picks a size in Settings.
- R14. VoiceOver says who sent each message and when an answer finishes, stops or fails.
- R15. Message text has 4.5:1 contrast or better in every accent color, light and dark.
- R16. Shared chats arrive as a readable document, and ratings claim only what they do.
- R17. UI tests send messages and get answers on iPhone and iPad through the shipping view model, store and views. Only model inference is replaced.

### Key Decisions

- **Saved chats with search is the feature (planner's proposal).** Losing one chat to start another is the largest gap. Governs R1-R8.
- **Stop keeps partial text (planner's proposal).** The person has already read it. Governs R9.
- **New Chat keeps, Delete deletes.** "Clear Chat" becomes "Delete Chat". Titles come from the first message. Governs R1, R2, R4.

### Key Flows

- F1. Return to an old chat (R2, R3, R10). Open Chats, type a word from an old answer, pick a match; the full chat shows, and the next message is answered with that chat's recent turns as context.
- F2. Stop an answer (R9, R14). Tap Stop while text arrives; the text stays, Send returns, the chat is saved, and the next message works.

### Acceptance Examples

- AE1. Covers R1, R6. Given chat A with messages, New Chat then relaunch shows an empty chat, and A is in the list.
- AE2. Covers R5. Given a version 1 `conversation.json`, first launch lists one chat with the same messages and IDs. A second launch still lists one.
- AE3. Covers R9. Given three chunks have arrived, Stop leaves exactly those three as the answer, also after relaunch. Given none, the message returns to the composer and no bubble remains.
- AE4. Covers R10. Opening B while an answer arrives in A leaves the partial answer in A and nothing in B.
- AE5. Covers R8. Given two windows with A open in the first, the second lists A as "Open in another window" and cannot open or delete it alone. Delete All closes A in the first, and A does not come back.
- AE6. Covers R11. Given stored temperature 1.6 and context window 16384 on a 4096-token model, the next request uses 1.0 and trims against 4096.

### Scope Boundaries

- PR #87, now merged, fixed failed-prompt cleanup (`discardUnansweredPrompts`), instructions applied to an empty chat, starter prompt retry and launch sheet order. Keep that behavior and its tests.
- Release work: versions, store copy, release workflows, the hosted privacy page.
- Deferred: chats in the iPad and Mac sidebar, sync, attachments, macOS and visionOS UI tests.

### Open Questions

All deferred; build the default now.

- Should old chats expire? Default: no.
- Should relaunch open the last chat? Default: yes, as today.
- Should rating buttons stay when nothing is sent? Default: yes, with honest labels.

---

## Planning Contract

### Key Technical Decisions

- KTD1. **One `ModelService` protocol is the only code that calls `SystemLanguageModel` or creates `LanguageModelSession`.** It gives availability, context size, sessions, summaries and generic structured output. A session exposes the real `Transcript`, a text stream, a single response and a rating call. The live version is a thin adapter that only maps errors to an app enum. Sessions must stay observable, or views will not update.
- KTD2. **`ScriptedModelService` is Debug-only and replaces inference alone.** It is chosen by the launch argument `-uiTestModel <script>`, beside the existing seed arguments. It decides text, timing, errors, availability and context size; everything else stays real. It cannot prove answer quality, speed, guardrails or Apple's transcript handling after an error, so those go on a manual device checklist.
- KTD3. **The view model owns the generation task.** Stop sets a reason before cancelling, so a stop, a chat switch and a failure are told apart. Rebuild the stopped transcript from the entries before the send plus the prompt and partial response, because newer systems can keep or revert the framework's own.
- KTD4. **One JSON file per chat, no index file.** `Application Support/Conversation/chats/<uuid>.json`, version 2, holds id, title, custom-title flag, created and updated dates, and messages. The parent directory is already excluded from backup.
- KTD5. **Import, verify, then remove.** Write the version 1 chat under a fixed id, read it back, compare, and only then remove `conversation.json`.
- KTD6. **Window ownership moves from the store to each chat.** Keep the weak owner, keyed by chat id. Remember deleted ids for the run, so a late save cannot bring a chat back.
- KTD7. **Limits come from `SystemLanguageModel.contextSize`**, which Apple back-deploys to 26.0. Use 4096 when the model is unavailable. Clamp where options are read as well as in the sliders.

### Assumptions

- `.dynamicTypeSize` may do nothing on macOS; if so, hide the Font Size row there. `Color.accentColor` may not follow `.tint`, so test the color the bubble really draws.
- Apple documents `GenerationError` for the 26 systems and `LanguageModelError` after them. Map both in the live adapter if the CI SDK has the new type.

### Risks & Dependencies

- The builder runs on Linux and cannot compile SwiftUI. Use `swiftc -parse` if a toolchain exists, then CI as the compiler.
- macOS runners can queue for hours and a new push cancels the old run, so finish a unit before pushing.
- Existing tests assert that a refresh deletes the saved chat. R1 changes that contract: assert instead that the old chat is still listed and complete.

### Sources

- `docs/ARCHITECTURE.md`, `AGENTS.md`, and Apple's documentation of `temperature`, `contextSize` and `TranscriptErrorHandlingPolicy`.

---

## Implementation Units

### PR1: Room for real UI tests

Waits on: nothing. The builder merges it.

### U1. CI with room to grow

- **Goal:** UI tests run in parallel, on iPhone and iPad, for stacked PRs too.
- **Requirements:** R17
- **Dependencies:** none
- **Files:** `.github/workflows/ci.yml`
- **Approach:** Remove the `branches` filter from `pull_request` only. Split the UI job in three: iPhone A runs `MainFlowsUITests`, iPad runs `RegularWidthUITests`, iPhone B runs everything else by exclusion, so a new class always runs somewhere. Do not edit `testflight.yml`.
- **Test scenarios:** `actionlint` is clean; the parts' test counts, read from the logs, add up to every test in `PrysmUITests`.
- **Verification:** A later PR whose base is not `main` shows CI jobs.

### U2. iPad journeys

- **Goal:** The split view has a real test.
- **Requirements:** R17
- **Dependencies:** U1
- **Files:** new `PrysmUITests/RegularWidthUITests.swift`, `docs/ARCHITECTURE.md`
- **Approach:** Use the existing seed and memory-store arguments, and first assert that the sidebar exists.
- **Test scenarios:**
  - Open Assistant, Model, Settings and Chat from the sidebar; each shows its title.
  - A draft survives leaving Chat, and rotation keeps the section.
  - The seeded chat shows in the detail pane, and Settings deletes it after confirmation.
- **Verification:** The iPad job log names these tests.

### PR2: Answers you can test and stop

Waits on: PR1 to merge first, so that the new CI applies. Leave open.

### U3. Model seam

- **Goal:** Every model call goes through `ModelService`, with no visible change.
- **Requirements:** R17
- **Dependencies:** none
- **Files:** new `ModelService.swift` and `ScriptedModelService.swift` in `Prysm/Models/`, `ConversationSeed.swift`, both view models, `PrysmApp.swift`, `ChatView.swift`, `LanguagesView.swift`, new `PrysmTests/ChatGenerationTests.swift`
- **Approach:** Per KTD1 and KTD2. Make one service at launch and pass it down, so every screen agrees. Scripts:
  - `reply`: streams a few chunks that quote the prompt and say how many earlier messages the session held.
  - `hold`: streams three chunks, then waits until cancelled. `silent`: waits before any text.
  - `fail-once` and `overflow-once`: throw, then behave as `reply`.
- **Test scenarios:**
  - Streaming and non-streaming sends each add one prompt and one response, and save once.
  - Crossing the trim threshold replaces the session and keeps every message on screen.
  - Overflow recovers with Auto-Summarize on, off, and when the summary itself fails.
  - An error ends the same way whether the session kept or dropped the prompt.
- **Verification:** `SystemLanguageModel.default` and `LanguageModelSession(` appear only in the live adapter, and removing the trim before a send fails a test.

### U4. Honest limits and one explanation

- **Goal:** Settings offer only what works, and unavailability reads the same everywhere.
- **Requirements:** R11, R12
- **Dependencies:** U3
- **Files:** `GenerationOptionsView.swift`, `LanguagesView.swift`, both view models, `ModelsTabTests.swift`, `SettingsTests.swift`
- **Approach:** Per KTD7. Temperature is 0 to 1, answers go up to half the context, the window up to all of it. Merge the copy in `availabilityErrorMessage` and `ContentViewModel.generate` into `ModelUnavailabilityReason`, without the words "Foundation Models Framework".
- **Test scenarios:** AE6 against the options the scripted session received; a larger reported context raises the maximum; each reason gives the same text in the sheet, alert, Model tab and an example.
- **Verification:** Only one file holds the unavailability copy.

### U5. Stop

- **Goal:** F2 works.
- **Requirements:** R9, R10
- **Dependencies:** U3
- **Files:** `ChatViewModel.swift`, `ChatInputView.swift`, `PrysmTests/ChatGenerationTests.swift`
- **Approach:** Per KTD3. The Send button becomes "Stop generating"; Escape does the same. Stop also ends summarizing. A stopped answer is saved and used as context like any other.
- **Test scenarios:**
  - AE3, with and without text, and with streaming off.
  - Stop during a summary leaves the full chat visible and the next send working. Stop as the last chunk lands gives one response.
  - Text typed while an answer arrives is not replaced by the returned message.
- **Verification:** Every send, starter prompts included, can be stopped.

### U6. Generation journeys

- **Goal:** Asking and being answered is proven through the interface.
- **Requirements:** R9, R17
- **Dependencies:** U4, U5
- **Files:** new `PrysmUITests/GenerationUITests.swift`, `RegularWidthUITests.swift`, `docs/ARCHITECTURE.md`
- **Approach:** Launch with `-uiTestModel` and the `disk` store. Wait on elements, never on fixed sleeps.
- **Test scenarios:**
  - Send, see text grow, see the answer once, also after relaunch. A later answer reports the right number of earlier messages.
  - `hold` then Stop on iPhone and iPad: partial text stays and Send returns.
  - `fail-once`: alert, message back, retry succeeds, one prompt bubble.
  - `overflow-once`: the answer arrives and every earlier message still shows. A Recipe example shows its result.
- **Verification:** Remove the save from `sendMessage`, see a failure, restore it.

### PR3: Saved chats

Waits on: PR2, by stacking on its branch. Leave open.

### U7. Chat library

- **Goal:** Chats are stored safely, including today's.
- **Requirements:** R3, R5, R7, R8
- **Dependencies:** U3
- **Files:** new `Prysm/Models/ChatLibrary.swift`, `ConversationStore.swift`, `ConversationSeed.swift`, new `ChatLibraryTests.swift`, `ConversationStoreTests.swift`
- **Approach:** Per KTD4, KTD5 and KTD6. Keep `StoredMessage`, the atomic write, the backup exclusion and the logging rule. Read the last open chat first so no empty state flashes, and the rest off the main actor. The `disk` test store becomes its own directory that a launch argument can empty.
- **Test scenarios:**
  - AE2, plus an import stopped after the write and before the removal.
  - With a corrupt file and a future version present, other chats load and no file changes.
  - Search matches a title, an old answer, `cafe` for an accented word, and nothing for blank text.
  - A failed write keeps the previous file. Two owners cannot claim one chat. Saving a deleted id does nothing.
- **Verification:** No code path removes a file that it could not read.

### U8. Switching chats

- **Goal:** Moving between chats never mixes them.
- **Requirements:** R1, R6, R8, R10
- **Dependencies:** U5, U7
- **Files:** `ChatViewModel.swift`, `InstructionChangeAlert.swift`, `PrysmTests/ConversationPersistenceTests.swift`
- **Approach:** Add new, open and delete operations. Leaving a chat stops generation, saves it, then replaces the session, reusing the restore path. An empty chat is never written. A switch resets ratings and errors.
- **Test scenarios:** AE1, AE4 and AE5; new instructions keep the old chat; deleting the open chat shows an empty one; a long chat shows in full but sends only recent turns.
- **Verification:** `activeSessionGeneration` still guards every write after an `await`.

### U9. Chats screen

- **Goal:** F1 works on every platform.
- **Requirements:** R1, R2, R3, R4, R8
- **Dependencies:** U8
- **Files:** new `Prysm/Views/ChatsView.swift`, `ChatView.swift`, `SettingsView.swift`, `PrysmApp.swift`, `NavigationCoordinator.swift`, `AdaptiveNavigationView.swift`, new `PrysmUITests/SavedChatsUITests.swift`, existing UI tests that use changed labels
- **Approach:** A sheet with `NavigationStack`, `List`, `.searchable` and day sections. Rename and Delete are swipe and context menu actions. The chat toolbar gets Chats and New Chat, and its title is the chat's name. Settings gets "Delete All Chats", with the count in its alert. Add New Chat with Shift-Command-N, leaving Command-N as New Window. `NavigationCoordinator.shared` moves every window at once, so give each window its own and route menu commands with `focusedSceneValue`.
- **Test scenarios:**
  - F1 on iPhone and iPad; the scripted answer proves the right history was sent.
  - A new name survives relaunch and another message.
  - Cancelling a delete keeps the chat; confirming removes it for good. Delete All leaves an empty state.
  - No chats and no results each show their own message. Two coordinators do not affect each other (unit).
- **Verification:** `NavigationCoordinator.shared` is gone.

### PR4: Readable, spoken, shareable

Waits on: PR3, by stacking on its branch. Leave open.

### U10. Readable text

- **Goal:** Text size and contrast suit the person.
- **Requirements:** R13, R15
- **Dependencies:** U9
- **Files:** `PrysmApp.swift`, `SettingsView.swift`, `SettingsReset.swift`, `MessageBubbleView.swift`, `TranscriptEntryView.swift`, their tests
- **Approach:** Add "System" as the default size and apply no override for it. Keep a size the person chose. Pick bubble fill and text as a tested pair per accent and appearance. Render Markdown headings and lists, which show as raw `#` and `-` today. Add Copy to code blocks.
- **Test scenarios:** Computed contrast for five accents in both appearances; no stored size gives no override; `large` still applies; Reset returns to System; headings, nested lists, tables and unclosed fences lose no characters.
- **Verification:** Default and largest-size screenshots are attached to the PR.

### U11. Spoken chat and audit

- **Goal:** Chat works by ear.
- **Requirements:** R14
- **Dependencies:** U10
- **Files:** `MessageBubbleView.swift`, `ChatView.swift`, `ChatInputView.swift`, `ChatsView.swift`, new `PrysmUITests/AccessibilityUITests.swift`
- **Approach:** Label bubbles by speaker without hiding the text. Announce finished, stopped and failed once each, never per chunk. Follow new text only while the person is at the bottom, and respect Reduce Motion.
- **Test scenarios:** `performAccessibilityAudit` on chat empty, chat with messages, Chats, Settings and Parameters, in light, dark and the largest text; bubbles expose the speaker. Fix what it finds.
- **Verification:** A unit test records exactly one announcement per finished answer.

### U12. Sharing, ratings, documents

- **Goal:** Exports are readable, and what the app says is true.
- **Requirements:** R16
- **Dependencies:** U9
- **Files:** new `ConversationExport.swift`, `ChatView.swift`, `SettingsView.swift`, `MessageBubbleView.swift`, `PRIVACY.md`, `README.md`, new `docs/device-checklist.md`; remove the unused `IconGenerator.swift`
- **Approach:** A `Transferable` Markdown file with title, date and speakers, plus plain text for apps that take only text. Build it when shared, not in the view body as today. Ratings read "Marked as helpful" and "Marked as not helpful" and can be changed. `PRIVACY.md` says that chats are kept, where, and how to delete them.
- **Test scenarios:** Export of code blocks, emoji, right-to-left text and a title with slashes; the plain-text form; changing a rating; the share sheet opens with the chat's title.
- **Verification:** The device checklist covers streaming, Stop, guardrails, overflow and restored context on the real model, marked as not run.

---

## Verification Contract

| Check | How | Where |
| --- | --- | --- |
| Workflow | `actionlint .github/workflows/ci.yml` | Linux |
| Build, unit and UI tests | Both "Build & Test" jobs and every part of the UI matrix | hosted CI |

Hosted macOS jobs run the Apple tests. The real model is probably unavailable there, so say in each PR which claims rest on the scripted model.
A skipped or cancelled job is not evidence. If a stacked PR shows no jobs, run `gh workflow run ci.yml --ref <branch>`. Record the tested SHA. Never run `testflight.yml` or `asc-submit.yml`.

### Polish checklist

- iPhone and iPad, light and dark, five accents, default and largest text: nothing clipped or overlapping.
- Empty, thinking, stopped, failed and unavailable states look deliberate.
- Long titles and words, emoji and right-to-left text fit in rows and bubbles.
- The keyboard never covers Stop or the last message, and every delete names what it deletes.

## Definition of Done

- R1-R17 are met, and each acceptance example has a named automated test.
- Every PR has a completed `ce-code-review` with no unresolved P0-P2 finding and green CI on its final commit.
- PR1 is merged. PR2 to PR4 are open and stacked, and each says that merging it uploads a TestFlight build.
- Debug output and abandoned attempts are gone from the diffs.
- The final report lists the owner's steps: approve the merges, run the device checklist, publish the hosted privacy text.
