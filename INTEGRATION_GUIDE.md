# Code Guide

How the app is put together, as of version 1.4.0. The original version of this file described integrating the 1.1.0 Settings and Tag Details screens; that work is long finished.

## Files

| File | Contents |
|---|---|
| `SpoolProgrammerApp.swift` | App entry point |
| `ContentView.swift` | Main screen and its cards, add and edit forms, status sheet |
| `NFCManager.swift` | Everything that talks to a tag |
| `FilamentModel.swift` | `FilamentType`, `SpoolSize`, `FilamentProfile`, `FilamentDatabase`, `RFIDTagData` |
| `ColorPickerView.swift` | Color picker, `SampledImage`, `PhotoColorSampler`, `CameraPicker` |
| `SettingsModel.swift` | `AppSettings` (UserDefaults) and `TemperatureUnit` |
| `SettingsView.swift` | Settings screen and `ProfileBackup` file document |
| `TagDetailsModel.swift`, `TagDetailsView.swift` | Sheet shown after a read |
| `TagFormats.swift` | `TagFormat`, detection, and the OpenSpool, OpenTag3D, TigerTag and Elegoo codecs |
| `NDEF.swift` | NDEF records and Type 2 TLV memory |
| `TigerTagTables.swift` | Generated from the TigerTag CC0 database; regenerate rather than edit |
| `FilamentLibrary.swift` | Open Filament Database client and screens |
| `SpoolInventory.swift`, `LabelView.swift` | Spools list (JSON in Application Support) and QR labels |
| `Localizable.xcstrings`, `InfoPlist.xcstrings` | Translations |
| `ACE_RFID_iOSTests/ACE_RFID_iOSTests.swift` | Unit tests |

The module is named `SpoolProgrammer`, so tests use `@testable import SpoolProgrammer`.

## Data model

`FilamentType` is a string wrapper, not an enum. Any material name is valid, which is what lets an unknown name survive a read and write. `FilamentType.allCases` is the list shown in pickers. The initializer maps the old `PLA Plus` to `PLA+`.

`FilamentProfile` is what the user saves: name, brand, type, SKU, temperatures.

`FilamentDatabase` stores profiles as JSON in UserDefaults under `allFilamentProfiles`. `filamentProfileSeedVersion` records which presets a user has already been given. Pass a `UserDefaults` suite to the initializer in tests.

`RFIDTagData` is the tag contents field for field: SKU, brand, material, color, temperatures, diameter, length. `toBytes()` and `fromBytes(_:)` are the only places that know the byte layout. Strings hold the tag value, so the brand is `AC`, not "Anycubic"; `TagBrand` converts.

`resolveProfile(in:)` matches a tag to a saved profile by brand and material, then by SKU. When only brand and material match, the tag's SKU is treated as belonging to that spool and no new profile is created.

## Main screen state

`ContentView` holds what will be written:

- `selectedProfile`, `selectedColor`, `selectedSpoolSize`
- `spoolSKU`: SKU for this write only; empty means use the profile's
- `customLength`: metres, when the amount is not a standard spool size

`selectedProfile` is a copy. After the edit sheet closes it is reloaded from the database by id.

## NFC

All operations go through `start(_:)`, which sets `currentOperation` and opens a session. The delegate connects to the tag and dispatches to `performRead`, `performWrite`, `performFormat` or `performLockCheck`.

Rules worth keeping:

- **Do not probe on the write path.** `identifyTag` sends GET_VERSION, and a tag that does not know the command drops its connection. It is only called where a failure is acceptable: after a read has its data, before a format, in Status, and after a write has already failed.
- **Never assume config pages.** Use `NTAGType.configPage` and `dynamicLockPage`. Page 41 is configuration on an NTAG213 and user data on an NTAG215.
- **The capability container is one-time programmable.** `formatTag` leaves a valid one alone and otherwise writes the size byte for that tag type.
- **End every operation with `endSession`.** It marks the operation settled so a late invalidation callback does not trigger a retry.
- **Report status with `setStatus(_:_:)`.** The level (info, success, error) drives the icon; do not encode meaning in the message text.

Retry budget per user action: two tag re-polls per session (`retryTag`), one session reopen (`canRetrySession`), one pass through the default passwords (`handleFailure`).

## Adding things

**A material:** add it to `FilamentType.allCases` and, if it has known temperatures, to `TemperatureSettings.defaults`. To ship it as an Anycubic preset, add it to `anycubicPresets()`, raise `currentSeedVersion`, and extend `addPresetsIntroduced(since:)` so existing users receive it once.

**A spool size:** add a case to `SpoolSize` with its length in metres (330 per kg).

**A setting:** add a key and published property to `AppSettings`, then a row in `SettingsView`.

**A tag field:** change `toBytes()` and `fromBytes(_:)` together and add a test against known bytes. Check the Android source first; the layout is shared.

## Tag formats

Every format is a pair of functions in `TagCodec`: `encode(_:as:)` returns the bytes to write from page 4, and `decode(_:)` tries each format in turn on memory read from page 4. Order matters in `decode`: ACE magic, TigerTag magic, the Elegoo header (before NDEF, because factory Elegoo tags also carry a URI record), then NDEF records.

`RFIDTagData` is the common model. Fields a format lacks are filled on decode from material defaults (bed temperature for OpenSpool and Elegoo, for example), and fields a format needs but the model lacks are derived (OpenTag3D density from the TigerTag table).

To add a format: add a case to `TagFormat`, write the codec with tests against the format's own published example bytes, and add it to `encode` and `decode`. NDEF formats set `isNDEF` so writes check the capability container.

## Localization

Text in `Text`, `Label`, `Button` and similar takes `LocalizedStringKey`, so literals are picked up automatically. Strings built in code (NFC status, errors) use `String(localized:)`. View helpers that take a label must declare it as `LocalizedStringKey`, not `String`, or the text is shown untranslated.

To find every key, build with `SWIFT_EMIT_LOC_STRINGS=YES` and read the `.stringsdata` files under DerivedData, or open the catalog in Xcode, which syncs it on build.

## Staying in step with the Android app

The reference is https://github.com/DnG-Crafts/ACE-RFID, under `Android/AceRFID/app/src/main/java/dngsoftware/acerfid/`. `MainActivity.java` has the tag read, write, format and password code; `Utils.java` has the material table and spool lengths. Its commits are titled only by version number, so diff the source to see what changed. Last compared at its v39 (February 2026). Its open PR #29 moves custom vendors into the brand field, which this app already does.

## Tests

```bash
xcodebuild test -project ACE_RFID_iOS.xcodeproj -scheme ACE_RFID_iOS -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
```

The tests cover the byte layout against the example tag in the ACE-RFID README, naming, per-spool data, profile storage and upgrade, backup, and tag type tables. Nothing that needs a real tag is covered.

## Releasing

See `APP_STORE_SUBMISSION.md`.
