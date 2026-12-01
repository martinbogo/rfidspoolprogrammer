# App Store Submission Guide - Version 1.3.0

## Current Version Info
- **Marketing Version:** 1.3.0
- **Build Number:** 4
- **Bundle ID:** com.martinbogo.spoolprogrammer
- **App Name:** Spool Programmer (Display: ACE Spool RFID Programmer)
- **Deployment Target:** iOS 18.0
- **Swift Version:** 5.0

Version 1.2.0 (build 3) was never submitted. The App Store still has 1.1.0, so 1.3.0 includes everything from 1.2.0.

## Pre-Submission Checklist

### 1. Code and Build
- [x] Builds for the simulator with no errors
- [x] Unit tests pass (20 tests)
- [x] Changes committed and pushed
- [ ] Tested on a physical iPhone with real tags (see below)

### 2. Device Tests Before Submitting
NFC cannot be tested in the simulator. Check these on a phone:
- [ ] Write and verify on NTAG213, NTAG215 and NTAG216
- [ ] Read a tag written by the Android app, and the reverse
- [ ] A "PLA+" tag shows the right material on the ACE (issue #2 history)
- [ ] An "AC" brand tag is recognised by the ACE
- [ ] Status on an NTAG215 reports no password protection on a blank tag
- [ ] Format on each tag size
- [ ] Pull the tag away mid-write: the app should retry, then report a clear error
- [ ] Camera and photo color pick

### 3. Features in This Release
- NFC: automatic retry when iOS drops the session or the tag moves (issue #10)
- NFC: verification happens in the same scan as the write
- NFC: correct lock and password pages for NTAG213, 215 and 216
- NFC: default passwords tried on protected tags
- Tags now match the Android app: brand "AC", material "PLA+", its SKUs and temperatures
- 13 more Anycubic materials and a 600 g spool size
- SKU for one spool only (issue #9) and custom filament amount in grams (issue #11)
- Profile export and import
- Color pick from a photo or the camera
- Tag memory dump in Status
- Shorter text throughout, confirmations before delete and format
- From 1.2.0: iOS 26 NFC scanning fixes, editable default profiles

### 4. App Store Connect Changes
- **Privacy:** the app now asks for camera access (color pick). Nothing is collected, so the privacy label stays "Data Not Collected".
- **Compatibility:** minimum iOS rises from 16.0 to 18.0.
- **Description:** rewritten for 1.3.0. The 1.1.0 text mentioned widget support and chamber temperatures, which the app does not have.
- **Screenshots:** replaced with four new ones.
- **Copyright:** 2026 Martin Bogomolni.
- **Age rating:** Apple's updated questionnaire answered; still 4+.

## Next Release: 1.4.0 (build 6)

Submitted for review on 2026-11-30. Set to release automatically once approved.

Resubmitted on 2026-11-30 after adding the localized listings, so 1.4.0 ships with German, French, Spanish, Italian and Simplified Chinese store pages (name, subtitle, description, keywords, promotional text, What's New). The text is in `appstore_metadata/localizations.json`; the localized pages reuse the English screenshots. The App Review notes start with a link to a video of 1.4.0 writing and reading a real tag (https://photos.app.goo.gl/dWVjvsDr8ZgjVCZn9). 1.3.0 (build 4) was withdrawn from review and its version renamed to 1.4.0, so 1.3.0 never shipped.

Build 5 was uploaded to TestFlight but shows the app in a translation instead of English on English-language phones (the Info.plist had no development region). Build 6 fixes it; do not ship build 5.

**iPhone Duo screenshots** are in `screenshots/duo/` at the simulator's native sizes: outer screen 1398 x 2034 (`01_outer_main`, `02_outer_picker`), inner screen 2853 x 2007 (`03_inner_main`, `04_inner_formats`). They go in the "iPhone Duo" slot of the version's App Previews and Screenshots. The slot accepts 1398 x 2034, 2034 x 1398, 2853 x 2007 and 2007 x 2853; all four are uploaded to 1.4.0. The layout was checked on the iPhone Duo simulator closed, half open and open.

App Store Connect changes it will need:
- **Privacy label**: still "Data Not Collected". The library downloads public data and sends nothing about the user, which Apple does not count as collection. The privacy policy now describes the requests.
- **Localizations**: add German, French, Spanish, Italian and Simplified Chinese listings, or the store shows English only. The in-app translations have not been reviewed by native speakers.
- **Description**: mention the five formats, the filament library and Spools.
- **Review notes**: the library needs internet; formats other than ACE need a matching reader to test fully.

Device checks before submitting, in addition to the list above:
- [ ] Write and read each format; read a tag from another app in each format where possible
- [ ] Elegoo tag on an Elegoo Canvas, OpenSpool tag on an OpenSpool reader or U1 extended firmware
- [ ] Library import over Wi-Fi and cellular, and offline (should show the retry message)
- [ ] Print a label

## Submission Steps

These are the steps used for 1.3.0. Xcode's Organizer (Product > Archive, then Distribute App) does the same job as steps 2 and 3 if an Apple ID is signed in under Xcode > Settings > Accounts.

### 1. Test, commit, push

```bash
xcodebuild test -project ACE_RFID_iOS.xcodeproj -scheme ACE_RFID_iOS -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
```

Raise `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in the project. The build number must be higher than any build already uploaded.

### 2. Archive

`xcodebuild` can sign with an App Store Connect API key instead of an Xcode account. The key file lives in `~/.appstoreconnect/private_keys/`; the Key ID and Issuer ID are under Users and Access > Integrations > App Store Connect API.

```bash
xcodebuild archive -project ACE_RFID_iOS.xcodeproj -scheme ACE_RFID_iOS -configuration Release -destination 'generic/platform=iOS' -archivePath build/SpoolProgrammer.xcarchive -allowProvisioningUpdates -authenticationKeyPath ~/.appstoreconnect/private_keys/AuthKey_KEYID.p8 -authenticationKeyID KEYID -authenticationKeyIssuerID ISSUERID
```

### 3. Upload

Create `ExportOptions.plist` with `method` set to `app-store-connect`, `destination` set to `upload`, `teamID` and `signingStyle` set to `automatic`, then:

```bash
xcodebuild -exportArchive -archivePath build/SpoolProgrammer.xcarchive -exportOptionsPlist ExportOptions.plist -exportPath build/export -allowProvisioningUpdates -authenticationKeyPath ~/.appstoreconnect/private_keys/AuthKey_KEYID.p8 -authenticationKeyID KEYID -authenticationKeyIssuerID ISSUERID
```

The build appears in App Store Connect within a few minutes.

### 4. Screenshots

Capture on the iPhone 17 Pro Max simulator (1320 x 2868) with a clean status bar:

```bash
xcrun simctl status_bar booted override --time "9:41" --batteryState charged --batteryLevel 100
```

```bash
xcrun simctl io booted screenshot screenshots/01_main_screen.png
```

App Store Connect needs them without an alpha channel and at a size its slot accepts:

| Slot | Size | Folder |
|---|---|---|
| iPhone with Dynamic Island, medium (required) | 1206 x 2622 | `screenshots/appstore_6.3/` |
| iPhone with Face ID, large | 1284 x 2778 | `screenshots/appstore_6.5/` |

`sips -z 2622 1206 in.png --out out.png` resizes. Converting to JPEG and back to PNG with `sips -s format` drops the alpha channel. For 1.3.0 only the medium slot was filled; the larger slots inherit it.

Current set: `01_main_screen`, `02_spool_settings`, `03_color`, `04_settings`.

### 5. Version page

In App Store Connect > Distribution, add the new version with the + next to iOS App, then fill in:

- **What's New** and **Promotional Text** (below)
- **Screenshots**, under App Previews and Screenshots
- **Build**: Add Build, pick the new build
- **App Review notes**: see `APP_REVIEW_NOTES.txt`
- **Release**: manual or automatic

**What's New in 1.3.0:**
```
More reliable writing
• Retries automatically if the connection drops
• Verifies in the same scan
• Fixed NFC scanning on iOS 26
• Correct status on NTAG215 and NTAG216 tags
• Tries default passwords on protected tags

New
• SKU for a single spool
• Custom filament amount in grams
• 13 more Anycubic materials, 600 g spools
• Pick a color from a photo
• Export and import profiles
• Tag memory dump

Tags now match the ACE-RFID Android app exactly.
Requires iOS 18 or later.
```

**Promotional Text:**
```
More reliable tag writing, per-spool SKUs, custom filament amounts, and tags that match the ACE-RFID Android app.
```

### 6. Submit

Save, then Add for Review and Submit for Review. Review usually takes up to 48 hours. With manual release, press Release after approval.

### 7. TestFlight

The uploaded build is available to the internal group (Spool Programmer Small Test Group) straight away. Adding the external group (Spool Programmer General Test Group) asks for What to Test notes and sends the build to beta review first.

## Problems Hit During 1.3.0

- **"NDEF is disallowed"** on upload: `com.apple.developer.nfc.readersession.formats` must list only `TAG`. Fixed in the entitlements and Info.plist.
- **"No Accounts"** on archive: Xcode had no Apple ID signed in. Solved with the API key flags above.
- **"Missing Compliance"** on the build: answered "None of the algorithms mentioned above". `ITSAppUsesNonExemptEncryption` is now false in Info.plist, so later builds skip the question.
- **"Unable to Add for Review"**: Apple's updated Age Ratings questionnaire had unanswered questions. Answered under App Information.
- **Screenshot size rejected**: 1320 x 2868 does not fit the required medium slot. Resized as described above.

## Version History

- **1.0 and 1.0.1 (October 2025):** Initial release with core NFC functionality
- **1.1.0 (build 2, 2025-10-08):** Settings screen and tag details
- **1.2.0 (build 3):** iOS 26 NFC fixes and editable default profiles. Never submitted; folded into 1.3.0.
- **1.3.0 (build 4, submitted 2026-11-30):** Withdrawn from review the same day and replaced by 1.4.0
- **1.4.0 (build 6, submitted 2026-11-30):** Adds the 1.3.0 features plus OpenSpool, OpenTag3D, TigerTag, Elegoo, the filament library, Spools, labels, localization and iPhone Duo layouts

## Current Status

- [x] Code complete
- [x] Version set to 1.4.0 (build 6)
- [x] Unit tests passing
- [x] Committed and pushed
- [x] Archived and uploaded to App Store Connect (2026-11-30)
- [x] iPhone and iPhone Duo screenshots uploaded
- [x] Localized App Store listings (de, fr, es, it, zh-Hans)
- [x] Device video linked in the App Review notes
- [x] Submitted for App Store review (2026-11-30), automatic release on approval
- [ ] Tested on a physical iPhone
- [ ] Released

The build was submitted without a device test. Release is automatic, so run the device checklist above on the TestFlight build as soon as possible. Build 5 was expired in TestFlight on 2026-11-30.
