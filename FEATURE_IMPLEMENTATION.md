# Feature Status

Current as of version 1.4.0 (build 5). Version 1.3.0 (build 4) is the build in App Review.

## Shipped

### Tags
- Formats: Anycubic ACE, OpenSpool, OpenTag3D v2.004, TigerTag (unsigned), Elegoo Canvas; detected on read
- Write verified in the same NFC session
- Automatic retry: the tag is polled for again up to twice, and a session iOS drops is reopened once
- Tag type identified with GET_VERSION; lock and password pages chosen per type
- NDEF writes check the capability container and the space it declares
- Default passwords (FFFFFFFF, 00000000) tried on protected tags; Format removes the password
- Status: static locks, dynamic locks, password settings, optional memory dump of every page

### Filament data
- ACE tags byte-identical to the ACE-RFID Android app: brand `AC`, material `PLA+`, its SKUs and temperatures; 16-byte type field
- Warning when an ACE material type is not one Anycubic Slicer Next knows
- 18 Anycubic presets and 12 generic profiles on a fresh install; all editable and deletable
- Filament library: Open Filament Database brands, product lines and colours
- 37 material types; unknown names read from a tag are preserved
- Spool sizes 0.25 to 5 kg, or a custom amount in grams
- SKU for a single spool; optional numbered increment after each write
- Profile export and import as JSON

### Spools
- Record of written or read tags with remaining grams, location and Spoolman ID
- Printable and shareable labels with a QR code (Spoolman link or SKU)

### Interface
- Write, Read, Status and Format pinned at the bottom
- Filament picker grouped by brand, with search
- A profile read from an unknown tag is offered, not saved automatically
- Tag details show the tag's contents and format
- Color from presets, RGB sliders, hex, a photo, or the camera
- Confirmation before deleting a profile, formatting a tag, or clearing the selection
- English, German, French, Spanish, Italian, Simplified Chinese

### Project
- Unit test target `ACE_RFID_iOSTests` (45 tests), including byte-level checks against each format's published examples and a real Elegoo spool dump

## Upgrades from earlier versions

- Saved profiles are kept. A stored type of `PLA Plus` is read as `PLA+`.
- The 13 Anycubic materials added in 1.3.0 are appended once. Profiles a user deleted are not brought back.
- Tags written by earlier versions (`Anycubic`, `PLA Plus`) are read correctly and matched to the same profiles.

## Not done

- **Prusa OpenPrintTag**: needs ISO 15693 (NFC-V) tags and CBOR.
- **Spoolman sync**: the app records a Spoolman ID but does not talk to a Spoolman server.
- **iCloud sync** of profiles and spools.
- **Temperature warnings** for values outside a material's usual range.
- **Widget**. The 1.1.0 App Store text mentioned one; it was never built.
- **Ultralight C tags** and **non-default passwords**.
- **Filament diameter** other than 1.75 mm in the editor.
- **Translations reviewed by native speakers**: all five were written without one.

## Not possible on iOS

- Reading a tag automatically, or launching the app, when a tag is detected. iOS background tag reading only works for NDEF tags, and ACE tags are not NDEF.

## Unverified on hardware

Nothing from 1.3.0 onward has been tested on a physical iPhone. Treat these as untested until it is: retries, in-session verify, tag type detection, password unlock, format, memory dump, every non-ACE format on a real reader, and how the ACE displays `PLA+`, `AC` and a custom amount. The Elegoo format is confirmed on hardware for PLA only, by its source. The checklist is in `APP_STORE_SUBMISSION.md`.
