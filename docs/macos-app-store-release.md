# Prysm macOS App Store release checklist

**Submission decision pending.** The release owner needs to confirm the original App Review feedback and the current age-rating questionnaire in App Store Connect.

## Evidence

- On December 13, 2026 UTC, the U.S. listing showed **4+** for the published iPad-designed app. It identifies Andrew Bierman as developer and Bierman Collective LLC as seller. [U.S. App Store listing](https://apps.apple.com/us/app/prysm-ai/id6754121721)
- The January 27, 2026 follow-up by `bisquebot` on issue #1 reports that App Review requested **17+** for macOS. The issue is a secondary account. The original review message, requested threshold, and rationale still need confirmation. [GitHub issue #1](https://github.com/andrew-bierman/Prysm/issues/1)
- The repository defines `AppConfig.contentRating` as `4+`. The Privacy Policy says Prysm is intended for people aged 13 and older and that it does not knowingly collect data from children under 13. The App Store rating is calculated from the App Store Connect questionnaire and any eligible override. [AppConfig.swift](../Prysm/Constants/AppConfig.swift) · [Privacy Policy](../PRIVACY.md#childrens-privacy) · [Apple’s age rating instructions](https://developer.apple.com/help/app-store-connect/manage-app-information/set-an-app-age-rating/)
- Prysm uses Apple’s Foundation Models for on-device chat and structured generation. Compare the actual macOS candidate and published mobile build for open-ended prompts, generated content and templates, tools and external links, and any differences in customization or content access. Check which controls are available to users, including base and custom instructions, and how each build handles model guardrail refusals. [Chat model](../Prysm/ViewModels/ChatViewModel.swift) · [Structured generation](../Prysm/ViewModels/ContentViewModel.swift) · [Generation Options](../Prysm/Views/GenerationOptionsView.swift) · [Guardrail errors](../Prysm/Models/FoundationModelsError.swift)
- The Prysm app target’s effective macOS deployment minimum is 26.0, matching the README. Apple lists 4+, 9+, 13+, 16+, and 18+ as the global App Store age categories for OS 26 and later. The earlier OS table lists 4+, 9+, 12+, and 17+. [Repository requirements](../README.md#requirements) · [Apple’s rating values](https://developer.apple.com/help/app-store-connect/reference/app-information/age-ratings-values-and-definitions/)

## Release owner checklist

1. Open the original macOS App Review conversation. Record the date, reviewed version and build, requested threshold, and rationale in the release record.
2. In **App Store Connect → Apps → Prysm → App Information → Age Ratings**, verify the current questionnaire answers against the reviewed macOS binary and the published mobile build. Record the calculated global rating, any relevant regional values, and the eligible higher overrides. Record earlier-OS values if they apply to a published platform.
3. Confirm the appropriate current value with App Review if the reported 17+ category is absent from the macOS choices. Record any confirmed override and the review message that supports it.
4. Once the feedback and questionnaire are verified, record the chosen rating and submission decision alongside the macOS build number.

| Release record field | Status |
| --- | --- |
| Original App Review message and rationale | Pending release-owner confirmation |
| Calculated rating and eligible override choices | Pending questionnaire review |
| Confirmed override and reason | Pending release-owner confirmation |
| macOS build and submission decision | Pending |
