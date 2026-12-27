# Prysm agent guide

Prysm is a SwiftUI chat app for iOS, iPadOS, macOS and visionOS 26+ that runs on Apple's on-device Foundation Models. Structure and data flow: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Build and test

Building needs macOS with Xcode 26 or later (Swift 6.0).

```sh
./build.sh iOS      # or macOS | visionOS | all

# Unit tests
xcodebuild -project Prysm.xcodeproj -scheme Prysm -destination 'platform=macOS' \
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="-" DEVELOPMENT_TEAM="" \
  -only-testing:PrysmTests test

# UI tests (iPhone simulator)
xcodebuild -project Prysm.xcodeproj -scheme Prysm -destination 'platform=iOS Simulator,id=<UDID>' \
  -only-testing:PrysmUITests -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO test
```

Linux has no SwiftUI or FoundationModels, so it can only parse the Swift files (`swiftc -parse`). There, the pull request's CI run (`.github/workflows/ci.yml`) is the compile check: it builds macOS and iOS and runs the unit and UI tests.

## Versions

Never edit a version. `MARKETING_VERSION` reads `0.0.0` on `main`, and CI fails a pull request that changes it. A merge to `main` tags the next `vX.Y.Z` from its commits (`.github/workflows/version.yml`) and starts TestFlight on the tag when the app changed. To choose a number, raise `start` in `.github/version.json`; if nothing in the app changed with it, start the build by hand (`gh workflow run testflight.yml --ref vX.Y.Z`). Start App Store submissions on a tag.

## Native SwiftUI

Build every screen from system containers and controls.

**Use**

- `NavigationStack` for each screen and sheet, and `NavigationSplitView` for the regular-width shell.
- `.navigationTitle` and `.toolbar` for titles and actions. A segmented switcher between sections of a screen goes in the `.principal` toolbar item.
- `Menu` for grouped actions.
- `.sheet` for modal tasks, with `.cancellationAction` and `.confirmationAction` toolbar items as the task needs.
- `Form` or `List` with `Section` headers and footers for settings, options and grouped content.
- `.safeAreaBar` or `.safeAreaInset` for controls attached to the bottom edge, such as the chat composer.
- `Button("Title", systemImage: ...)` on every toolbar/sheet action, with iOS 27.0/27.1+ vertical-bar APIs (`.topBarPinnedTrailing`, `ToolbarOverflowMenu`, `.toolbarVerticalBehavior(.disabled)`, `.axisBehavior(.horizontalOnly)`) gated via `#if os(iOS) && compiler(>=6.4)` + `#available(iOS 27.0/27.1, *)`. Never hide action bars with `.toolbar(.hidden, ...)`, and verify iOS UI PRs with an `iPhone Duo` Simulator build on `macmini-andrew` (see [REVIEW.md](REVIEW.md)).

**Do not use**

- Sticky or pinned custom headers outside the `ScrollView` or `List`, including a header or picker stacked above it in a `VStack`.
- Custom popovers or menus.
- Hand-drawn card stacks (padding, material background, rounded rectangle) in place of `Form` rows.
- A bottom bar placed as a `VStack` sibling of the scrolling content.

## UI-visible labels

`PrysmUITests` finds elements by their visible text and accessibility labels. When you change a label, update the UI tests that use it in the same change.
