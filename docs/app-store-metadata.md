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
| Subtitle | `Private On-Device AI Chat` |
| Promotional text | `Chat with an AI assistant that runs completely on your iPhone, iPad, or Mac. Fast, private, and free—no account, no cloud, and no subscription.` |
| Keywords | `AI,assistant,chat,Apple Intelligence,on-device,private,privacy,writing,offline,productivity,notes` |
| Primary category | `Productivity` |
| Secondary category | `Utilities` |
| Copyright | `© 2026 Andrew Bierman. All rights reserved.` |

### Description

```text
Prysm AI is a private AI assistant that runs directly on your iPhone, iPad, and Mac using Apple Intelligence. No account, no cloud servers, and no subscriptions—your conversations stay on your device.

KEY FEATURES:

● 100% On-Device Privacy
Every message is processed locally on your Apple device. Your chats never leave your hardware and are never used to train external models.

● Fast, Natural Conversations
Stream responses live, set custom instructions to match your style, and search or export past conversations as Markdown anytime.

● Built-In Creative & Productivity Tools
Draft recipes, travel itineraries, emails, book summaries, stories, and product reviews with structured templates and curated prompt examples.

● Works Offline & Across Your Devices
Designed specifically for iPhone, iPad, and Mac with Light and Dark appearance, customizable themes, Dynamic Type, and VoiceOver support.

● Completely Free
No subscriptions, no API keys, no ads, and no tracking.

PERFECT FOR:
• Writers, students, and researchers
• Professionals drafting notes and emails
• Anyone who wants helpful AI without sending personal data to the cloud
```

### What's New

```text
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
