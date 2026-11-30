# Spool Programmer

An iOS application for programming RFID tags (NTAG213/215/216) for Anycubic 3D printer filament spools.

[Download Spool Programmer for Free on the Apple App Store](https://apps.apple.com/us/app/spool-programmer/id6753324939)

## Features

- **Read, write, format**: NTAG213, NTAG215 and NTAG216 tags in the ACE-RFID format
- **Same tags as the Android app**: brand, material names and SKUs match ACE-RFID, so tags are interchangeable
- **Filament profiles**: Anycubic presets plus your own, with export and import
- **Per-spool data**: a SKU for one tag only, and a custom filament amount in grams
- **Color**: presets, RGB sliders, hex entry, or pick from a photo
- **Tag status**: lock bits, password settings and an optional memory dump
- **Password-protected tags**: the default passwords are tried automatically

## Requirements

- iOS 18.0 or later
- iPhone with NFC capability (iPhone 7 or later)
- NTAG213, NTAG215, or NTAG216 compatible RFID tags

## Based On

This iOS app is based on the [ACE-RFID](https://github.com/DnG-Crafts/ACE-RFID) project by DnG-Crafts, which provides Android and Windows applications for the same purpose.

## Installation

### Using Xcode

1. Open `ACE_RFID_iOS.xcodeproj` in Xcode (technical project name)
   - The app displays as **"Spool Programmer"** to users
2. Connect your iPhone
3. Select your development team in the project settings
4. Build and run on your device (NFC does not work in the simulator)

### Important Setup Steps

1. **Enable NFC Capability**:
   - Select the project in Xcode
   - Go to "Signing & Capabilities"
   - Click "+ Capability" and add "Near Field Communication Tag Reading"

2. **Update Bundle Identifier**:
   - Change the bundle identifier from `com.yourcompany.ACE-RFID-iOS` to your own

3. **Configure Code Signing**:
   - Select your development team in the project settings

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

### Backup

Settings > Profiles > **Export** saves all profiles as a JSON file. **Import** adds the profiles that are not already present.

## Tag Format

The app uses the same tag format as the original ACE-RFID project:

- **Pages 4**: Magic bytes (0x7B, 0x00, 0x65, 0x00)
- **Pages 5-9**: SKU (20 bytes)
- **Pages 10-14**: Brand (20 bytes)
- **Pages 15-19**: Material Type (20 bytes)
- **Page 20**: Color (ABGR format, 4 bytes)
- **Page 24**: Extruder temperature (min/max, 4 bytes)
- **Page 29**: Bed temperature (min/max, 4 bytes)
- **Page 30**: Filament parameters (diameter/length, 4 bytes)
- **Page 31**: Constant 1000 (0xE8, 0x03, 0x00, 0x00)

## Technical Details

### Architecture

- **SwiftUI**: Modern declarative UI framework
- **Core NFC**: Native iOS NFC tag reading/writing
- **MVVM Pattern**: Clean separation of concerns
- **ObservableObject**: Reactive data management

### Key Files

- `ContentView.swift`: Main UI and coordination
- `NFCManager.swift`: NFC tag reading/writing logic
- `FilamentModel.swift`: Data models and database management
- `ColorPickerView.swift`: Advanced color picker interface

### NFC Tag Commands

The app uses standard MIFARE commands:
- **READ (0x30)**: Read 4 pages (16 bytes) at once
- **WRITE (0xA2)**: Write 1 page (4 bytes) at a time

## Known Limitations

- NFC only works on physical devices, not in the simulator
- Writing can be slower than Android due to iOS NFC session restrictions
- Some tags may require formatting before first use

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

## Contributing

Feel free to submit issues and pull requests to improve the app!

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
