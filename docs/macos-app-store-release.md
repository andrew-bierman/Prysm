# Prysm macOS App Store Release Record

**Resolved:** macOS App Store age rating raised to **17+** (mapped to **18+** under OS 26+ global age rating categories) per App Review feedback on [GitHub issue #1](https://github.com/andrew-bierman/Prysm/issues/1).

## Age Rating Configuration

| Field | Value |
| --- | --- |
| AppConfig `contentRating` | `17+` |
| OS 26+ Global Category | `18+` (earlier OS table: `17+`) |
| Marketing Version | `1.0.1` |
| Export Compliance | `ITSAppUsesNonExemptEncryption = NO` |
| App Privacy | Data Not Collected (all Nos) |
| Privacy Policy URL | `https://biermancollective.com/privacy-policy` |
| Support URL | `https://github.com/andrew-bierman/Prysm/issues` |

## App Store Connect Questionnaire Guidance

- **Unrestricted Web Access**: No (Prysm only links to Support, Privacy Policy, and Terms of Service in Settings).
- **In-App Controls / User-Generated Content / Open-Ended AI**: Prysm uses Apple's on-device Foundation Models for open-ended chat and structured generation with optional custom instructions; set the age rating override to **17+** (**18+** on OS 26+) to satisfy macOS App Review.

## Release Notes (Version 1.0.1)

> Updated age rating to 17+ (18+ on OS 26+) per App Store Review guidelines, along with cross-platform Markdown rendering, session stability fixes, and privacy manifest updates.

## Automated Build & Upload

Mac and iOS builds are archived and uploaded to TestFlight / App Store Connect via `.github/workflows/testflight.yml` using App Store Connect API Cloud-Managed signing (`APP_STORE_CONNECT_API_KEY_*`).
