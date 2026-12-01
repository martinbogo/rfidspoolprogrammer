# Spool Programmer

An iOS application for programming RFID tags (NTAG213/215/216) for Anycubic 3D printer filament spools.

[Download Spool Programmer for Free on the Apple App Store](https://apps.apple.com/us/app/spool-programmer/id6753324939)

## Features

- **Five tag formats**: Anycubic ACE, OpenSpool, OpenTag3D, TigerTag and Elegoo, read and written on NTAG213, NTAG215 and NTAG216 tags. The format is detected automatically on read.
- **Same ACE tags as the Android app**: brand, material names and SKUs match ACE-RFID, so tags are interchangeable
- **Filament library**: import profiles from the Open Filament Database (186 brands), including colours and temperatures
- **Spools**: a list of tagged spools with remaining weight, location and Spoolman ID, plus printable QR labels
- **Per-spool data**: a SKU for one tag only (optionally numbered for batches), and a custom amount in grams
- **Color**: presets, RGB sliders, hex entry, or pick from a photo
- **Reliable writes**: verified in the same scan, with automatic retry if the connection drops
- **Tag status**: lock bits, password settings and an optional memory dump; default passwords are tried automatically
- **Languages**: English, German, French, Spanish, Italian and Simplified Chinese
- **iPhone Duo**: one column on the outer screen, Filament and Spool side by side on the inner screen

## Requirements

- iOS 18.0 or later
- iPhone with NFC capability (iPhone 7 or later)
- NTAG213, NTAG215, or NTAG216 compatible RFID tags

## Based On

This iOS app is based on the [ACE-RFID](https://github.com/DnG-Crafts/ACE-RFID) project by DnG-Crafts, which provides Android and Windows applications for the same purpose.

## Building from Source

1. Open `ACE_RFID_iOS.xcodeproj` in Xcode (the app itself is named **Spool Programmer**)
2. Select the `ACE_RFID_iOS` target and set your own development team and bundle identifier under Signing & Capabilities
3. Connect an iPhone and run. NFC does not work in the simulator.

The NFC Tag Reading capability is already configured. The entitlement lists only the `TAG` format; App Store Connect rejects builds that also list `NDEF`.

## Usage

### Reading a Tag

1. Tap **Read**
2. Hold the top of the iPhone near the tag
3. The filament, color, amount and SKU on the tag are loaded

### Writing a Tag

1. Select a filament
2. Set the color and amount
3. Optionally enter a SKU for this spool only
4. Tap **Write** and hold the iPhone near the tag

The write is verified before the scan ends.

### Adding Filaments

Tap **+**, enter the brand, type, SKU and temperatures, then **Add**.

### Tag Status

**Status** shows lock bits and password settings. Turn on **Memory Dump in Status** in Settings to include every page.

### Formatting a Tag

**Format** erases the filament data. If the tag is protected with a default password, the password is removed.

### Choosing a Format

The format menu on the Spool card picks what the next write produces. Settings > Default Format sets what it starts as. Reading a tag switches to that tag's format.

| Format | Printers | Tags |
|---|---|---|
| Anycubic ACE | Anycubic ACE Pro (Kobra S1, Kobra 3) | NTAG213/215/216 |
| OpenSpool | OpenSpool readers, Snapmaker U1 with extended firmware | NTAG215/216 |
| OpenTag3D | OpenTag3D readers | NTAG215/216 |
| TigerTag | TigerTag readers (unsigned tags) | NTAG213/215/216 |
| Elegoo | Elegoo Canvas | NTAG213/215/216 |

The Elegoo format is reverse-engineered and has only been confirmed with PLA.

### Filament Library

Tap the books icon on the Filament card. Pick a brand, a product line and a colour. The app saves a profile with the database's temperatures and fills in the colour and spool weight. The library needs an internet connection.

### Spools and Labels

The tray icon opens Spools: every tag written (Settings > Save Written Tags to Spools) or saved from a read. Each spool keeps its remaining weight, location and Spoolman ID. **Label** prints or shares a label with a QR code; with a Spoolman ID the code is a Spoolman link, otherwise the SKU.

### Batches

Enter a numbered SKU such as `SPOOL-001` and turn on Settings > Increment SKU After Write. Each successful write moves the SKU on by one.

### Backup

Settings > Profiles > **Export** saves all profiles as a JSON file. **Import** adds the profiles that are not already present.

## Tag Formats

### Anycubic ACE

The same layout as the ACE-RFID project. Offsets are NTAG pages (4 bytes each):

- **Page 4**: Magic bytes (0x7B, 0x00, 0x65, 0x00)
- **Pages 5-9**: SKU (20 bytes)
- **Pages 10-14**: Brand (20 bytes)
- **Pages 15-18**: Material type (16 bytes; page 19 stays empty)
- **Page 20**: Color (ABGR, 4 bytes)
- **Page 24**: Extruder temperature (min/max, little-endian)
- **Page 29**: Bed temperature (min/max, little-endian)
- **Page 30**: Diameter in 0.01 mm, then length in metres
- **Page 31**: Constant 1000 (0xE8, 0x03, 0x00, 0x00)

Conventions shared with the Android app:

- The brand "Anycubic" is stored as `AC`. The app shows it as "Anycubic".
- PLA+ is stored as `PLA+`. Tags from versions before 1.3.0 say `PLA Plus` and are still read correctly.
- Black is stored as 1,1,1 because the printer treats 0,0,0 as transparent.
- Filament amount is a length: 330 m per kg, so 1 kg is 330, 600 g is 198, 250 g is 82.
- Material names the app does not know are kept as they are.

Anycubic Slicer Next matches a tag to a filament preset by the material type. A type that is not one of Anycubic's (PLA, PLA+, PLA Matte, PETG, ABS and so on) may sync but be refused for remote printing with "no compatible filament". The Spool card warns when that applies.

### Other formats

- **OpenSpool**: an NDEF `application/json` record with `protocol`, `version`, `type`, `color_hex`, `brand`, `min_temp` and `max_temp` ([spec](https://github.com/spuder/OpenSpool)). Kept under 255 bytes, the most the reference firmware reads.
- **OpenTag3D**: an NDEF `application/opentag3d` record holding the 224-byte v2.004 map ([spec](https://opentag3d.info/spec)). Density comes from the TigerTag material table when the profile has none.
- **TigerTag**: pages 4 to 39, big-endian, standard unsigned tag; material, aspect and brand are IDs from the TigerTag database, bundled in `TigerTagTables.swift` ([spec](https://github.com/TigerTag-Project/TigerTag-RFID-Guide)).
- **Elegoo**: pages 16 to 24 as the ELG-RFID app writes them ([source](https://github.com/DnG-Crafts/ELG-RFID)).

## Technical Details

### Key Files

- `ContentView.swift`: main screen, filament add and edit forms, status sheet
- `NFCManager.swift`: NFC sessions, read, write, verify, format, status, retries
- `FilamentModel.swift`: materials, profiles, storage, and the tag encoder and decoder
- `TagFormats.swift`: format detection and the OpenSpool, OpenTag3D, TigerTag and Elegoo codecs
- `NDEF.swift`: NDEF records on Type 2 tags
- `TigerTagTables.swift`: generated TigerTag material, brand and aspect IDs
- `FilamentLibrary.swift`: Open Filament Database client and screens
- `SpoolInventory.swift`, `LabelView.swift`: Spools list and QR labels
- `Localizable.xcstrings`, `InfoPlist.xcstrings`: translations
- `ColorPickerView.swift`: color picker and photo sampling
- `SettingsModel.swift`, `SettingsView.swift`: preferences and profile backup
- `TagDetailsModel.swift`, `TagDetailsView.swift`: the sheet shown after a read
- `ACE_RFID_iOSTests/`: unit tests for the tag format, naming and profile storage

`ContentView_Old.swift` and `ColorPickerView_Old.swift` are not part of the build.

### NFC Commands

- **READ (0x30)**: reads 4 pages (16 bytes)
- **WRITE (0xA2)**: writes 1 page (4 bytes)
- **GET_VERSION (0x60)**: identifies NTAG213, 215 or 216, which decides where the lock and password pages are
- **PWD_AUTH (0x1B)**: tries the default passwords FFFFFFFF and 00000000 on a protected tag

Configuration pages by tag type:

| Tag | User memory | Dynamic lock page | Config page (AUTH0) |
|---|---|---|---|
| NTAG213 | 144 bytes | 40 | 41 |
| NTAG215 | 504 bytes | 130 | 131 |
| NTAG216 | 888 bytes | 226 | 227 |

### Write Flow

1. Write pages 4 through 31.
2. If a page fails, poll for the tag again and restart, up to twice.
3. If it still fails, identify the tag and read its lock and password settings. A tag protected with a default password is unlocked and written again.
4. Read the pages back in the same session and compare (unless Verify After Write is off).

If iOS ends the session unexpectedly, the app reopens it once.

## Known Limitations

- NFC only works on a physical iPhone, not in the simulator
- Tags with a non-default password cannot be written
- Bambu Lab tags are encrypted and are not supported
- Bambu Lab, Creality, QIDI and official Snapmaker tags use MIFARE Classic, which iPhones cannot read or write
- Prusa OpenPrintTag uses ISO 15693 tags and is not supported yet
- Filament diameter is fixed at 1.75 mm
- The app cannot launch automatically when a tag is detected; iOS only does that for NDEF tags

## Troubleshooting

### "NFC is not available"
- Ensure you're running on a physical iPhone 7 or later
- NFC does not work in the simulator

### "Write failed"
- Hold the top of the iPhone still, just above the tag
- Check the tag with **Status**: locked or password-protected tags cannot be written
- Use NTAG213, 215 or 216 tags

### "NFC interrupted"
- The app retries once on its own
- If it keeps happening, restart the iPhone

## Development

Run the unit tests:

```bash
xcodebuild test -project ACE_RFID_iOS.xcodeproj -scheme ACE_RFID_iOS -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
```

## Version History

- **1.4.0**: OpenSpool, OpenTag3D, TigerTag and Elegoo formats; filament library from the Open Filament Database; Spools with QR labels; numbered batch SKUs; filament picker with search; Write always on screen; read results no longer saved as profiles automatically; ACE type limited to 16 bytes with a warning for non-Anycubic types; German, French, Spanish, Italian and Chinese; VoiceOver labels.
- **1.3.0**: NFC retries and in-session verify, correct handling of NTAG213/215/216, default passwords, tags identical to the Android app (`AC`, `PLA+`), 13 more Anycubic materials, 600 g spools, per-spool SKU, custom amount in grams, profile export and import, color from a photo, memory dump, shorter text throughout, unit tests. Includes the iOS 26 scanning fixes from 1.2.0, which was never released.
- **1.1.0**: Settings screen and tag details
- **1.0**: Initial release

## Contributing

Issues and pull requests are welcome.

## Support This Project

<div align="center">

### ☕ Enjoying this app?

If you find **Spool Programmer** useful and want to support its development:

[![Ko-fi](https://img.shields.io/badge/Ko--fi-Support%20Development-FF5E5B?style=for-the-badge&logo=ko-fi&logoColor=white)](https://ko-fi.com/martinbogo)

**[☕ Give me a tip on Ko-Fi!](https://ko-fi.com/martinbogo?amount=1)**

Your tip helps maintain and improve this free, open-source app! ❤️

</div>

---

## License

**MIT License** - See [LICENSE](LICENSE) file for details.

This iOS implementation is licensed under the MIT License, allowing free use,
modification, and distribution with attribution.

### Attribution

This project uses the RFID tag format and protocol documentation from the 
[ACE-RFID project](https://github.com/DnG-Crafts/ACE-RFID) by DnG-Crafts.

Filament library data comes from the [Open Filament Database](https://github.com/OpenFilamentCollective/open-filament-database) (MIT). TigerTag IDs come from the [TigerTag reference database](https://github.com/TigerTag-Project/TigerTag-RFID-Guide) (CC0).

- **Tag Format**: Based on ACE-RFID documentation
- **Protocol**: N033 Material box communication protocol
- **iOS Implementation**: Original code written in Swift/SwiftUI (MIT Licensed)

This is an independent iOS port that provides equivalent functionality to the
original Android, Windows, and Arduino implementations.

## Credits

- **Original ACE-RFID Project**: [DnG-Crafts/ACE-RFID](https://github.com/DnG-Crafts/ACE-RFID)
- **Tag Format & Protocol**: DnG-Crafts
- **iOS Implementation**: Martin, October 2025
- **License**: MIT (for iOS implementation)

## Support

For issues related to the tag format or Anycubic printer compatibility, please refer to the original ACE-RFID project documentation.
