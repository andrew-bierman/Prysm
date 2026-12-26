# Prysm App Store & TestFlight Metadata

Canonical release metadata and automated distribution reference for `andrew-bierman/Prysm`.

## Canonical URLs

| Field | Value |
| --- | --- |
| Privacy Policy URL | `https://biermancollective.com/privacy-policy` |
| Support URL | `https://github.com/andrew-bierman/Prysm/issues` |
| Terms of Service URL | `https://github.com/andrew-bierman/Prysm/blob/main/TERMS.md` |

## Store Listing

`.github/workflows/asc-submit.yml` sends this copy to App Store Connect, as mapped in `.github/asc-submit.json`. It matches the App Store constants in `Prysm/Constants/AppConfig.swift`, so change both together. The one difference is the keywords: the list there is 104 characters when joined, over Apple's limit of 100, so `GPT` is left out here.

The workflow does not touch the age rating. It stays at the 17+ set in App Store Connect ([release record](macos-app-store-release.md)).

| Field | Value |
| --- | --- |
| Subtitle | `Powered by Apple Intelligence` |
| Promotional text | `Experience the future of AI assistance with Prysm AI - built on Apple's Foundation Models for uncompromising privacy and performance.` |
| Keywords | `AI,assistant,chat,Apple Intelligence,Foundation Models,on-device,privacy,language model,productivity` |
| Primary category | `Productivity` |
| Secondary category | `Utilities` |
| Copyright | `© 2026 Andrew Bierman. All rights reserved.` |

### Description

```text
Prysm AI brings the power of advanced language models directly to your Apple devices, with a focus on privacy, performance, and ease of use.

KEY FEATURES:

● Private & Secure
All processing happens on-device using Apple's Foundation Models framework. Your conversations never leave your device, ensuring complete privacy.

● Smart Conversations
Engage in natural, contextual conversations with an AI that understands nuance and can help with a wide variety of tasks.

● Creative Tools
Generate structured content including recipes, travel itineraries, book summaries, and product reviews with specialized templates.

● Adaptive Interface
Beautiful, native experience optimized for iPhone, iPad, and Mac with support for light/dark modes and customizable themes.

● No Subscription Required
Completely free with no subscriptions, no ads, and no tracking.

● Examples Library
Get inspired with curated prompts and templates across categories like productivity, creativity, learning, and entertainment.

PERFECT FOR:
• Students and educators
• Writers and content creators
• Developers and designers
• Business professionals
• Anyone curious about AI

Prysm AI respects your privacy while delivering powerful AI capabilities. No account required, just pure AI assistance when you need it.

Built with SwiftUI and powered by Apple Intelligence, Prysm AI represents the future of on-device AI assistance.
```

### What's New

```text
Version 1.0.2
• Responses now stream live as they are generated
• Clear guidance when Apple Intelligence is unavailable on your device
• New empty-chat state and loading indicator
• Custom instructions now apply to chat conversations
```

## App Privacy (Nutrition Label)

- **Data Not Collected** (all questionnaire categories: **No**).
- `Prysm/PrivacyInfo.xcprivacy` declares:
  - `NSPrivacyTracking = false`
  - `NSPrivacyTrackingDomains = []`
  - `NSPrivacyCollectedDataTypes = []`
  - `NSPrivacyAccessedAPITypes`: `NSPrivacyAccessedAPICategoryUserDefaults` with reason `CA92.1` (app-only preferences).

## Export Compliance

- `INFOPLIST_KEY_ITSAppUsesNonExemptEncryption = NO` is configured on the `Prysm` target in `Prysm.xcodeproj/project.pbxproj` (Debug and Release).
- TestFlight and App Store builds bypass the Missing Compliance prompt automatically.

## Automated TestFlight Distribution

Workflow: `.github/workflows/testflight.yml`

- Uses App Store Connect API Cloud-Managed signing (`ExportOptions-AppStore.plist` with `signingStyle = automatic`, `method = app-store-connect`, `destination = upload`, `teamID = 666HGMV2LU`).
- Requires only the 3 App Store Connect API secrets (`APP_STORE_CONNECT_API_KEY_ID`, `APP_STORE_CONNECT_ISSUER_ID`, `APP_STORE_CONNECT_API_KEY_BASE64`); no `.p12` certificates or manual provisioning profiles are stored or imported.
- Archives iOS unsigned and macOS ad-hoc, then runs `xcodebuild -exportArchive -allowProvisioningUpdates` with ASC API key authentication.
- Runs on version tags only. A merge to `main` tags the next version (`.github/workflows/version.yml`), and starts this workflow on the tag when the app, project, export options, `Scripts/`, `AppIcon.png`, or the workflow itself changed.
- Can also be run by hand on a tag: `gh workflow run testflight.yml --ref vX.Y.Z` (`platform`: `ios` | `macos` | `all`, optional `build_number`). Start `asc-submit.yml` on a tag too.
