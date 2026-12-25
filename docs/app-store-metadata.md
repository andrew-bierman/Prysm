# Prysm App Store & TestFlight Metadata

Canonical release metadata and automated distribution reference for `andrew-bierman/Prysm`.

## Canonical URLs

| Field | Value |
| --- | --- |
| Privacy Policy URL | `https://biermancollective.com/privacy-policy` |
| Support URL | `https://github.com/andrew-bierman/Prysm/issues` |
| Terms of Service URL | `https://github.com/andrew-bierman/Prysm/blob/main/TERMS.md` |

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
- Runs automatically on pushes to `main` that change the app, project, export options, `Scripts/`, `AppIcon.png`, or the workflow itself. Can also be run manually via `workflow_dispatch` (`platform`: `ios` | `macos` | `all`, optional `build_number`).
