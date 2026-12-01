# Feature Status

Current as of version 1.3.0 (build 4).

## Shipped

### Tags
- Read, write and format NTAG213, NTAG215 and NTAG216
- Write verified in the same NFC session
- Automatic retry: the tag is polled for again up to twice, and a session iOS drops is reopened once
- Tag type identified with GET_VERSION; lock and password pages chosen per type
- Default passwords (FFFFFFFF, 00000000) tried on protected tags; Format removes the password
- Status: static locks, dynamic locks, password settings, optional memory dump of every page

### Filament data
- Tags byte-identical to the ACE-RFID Android app: brand `AC`, material `PLA+`, its SKUs and temperatures
- 18 Anycubic presets and 12 generic profiles on a fresh install; all editable and deletable
- 37 material types; unknown names read from a tag are preserved
- Spool sizes 0.25, 0.5, 0.6, 0.75, 1, 2, 3 and 5 kg, or a custom amount in grams
- SKU for a single spool, without changing the saved profile
- Profile export and import as JSON

### Interface
- Color from presets, RGB sliders, hex, a photo, or the camera
- Settings: default size, temperature unit, verify after write, haptics, memory dump
- Tag details sheet after a read
- Confirmation before deleting a profile or formatting a tag

### Project
- Unit test target `ACE_RFID_iOSTests` (20 tests)

## Upgrades from earlier versions

- Saved profiles are kept. A stored type of `PLA Plus` is read as `PLA+`.
- The 13 Anycubic materials added in 1.3.0 are appended once. Profiles a user deleted are not brought back.
- Tags written by earlier versions (`Anycubic`, `PLA Plus`) are read correctly and matched to the same profiles.

## Not done

- **VoiceOver labels**: only a few controls are labelled. See `ACCESSIBILITY_ENHANCEMENTS.md`.
- **Temperature warnings** for values outside a material's usual range.
- **Widget**. The 1.1.0 App Store text mentioned one; it was never built.
- **Other tag formats** such as OpenTag3D (issue #13).
- **Ultralight C tags**.
- **Non-default passwords**.
- **Filament diameter** other than 1.75 mm.

## Not possible on iOS

- Reading a tag automatically, or launching the app, when a tag is detected. iOS background tag reading only works for NDEF tags, and ACE tags are not NDEF.

## Unverified on hardware

Version 1.3.0 was submitted without a test on a physical iPhone. Until that is done, treat these as untested: retries, in-session verify, tag type detection, password unlock, format, memory dump, and how the ACE displays `PLA+`, `AC` and a custom amount. The checklist is in `APP_STORE_SUBMISSION.md`.
