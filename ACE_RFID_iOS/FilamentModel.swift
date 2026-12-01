//
//  FilamentModel.swift
//  ACE RFID iOS
//
//  Data models for filament management
//

import Foundation
import SwiftUI

// MARK: - Debug Helper
private func debugLog(_ message: String) {
    #if DEBUG
    print(message)
    #endif
}

// MARK: - Filament Material Types

/// A material name exactly as it is stored on the tag. The names match the
/// ACE-RFID Android app so that tags written by either app are identical.
/// Any other string is still valid, which keeps unknown materials intact
/// when a tag is read and written back.
struct FilamentType: RawRepresentable, Hashable, Codable {
    let rawValue: String
    
    init(rawValue: String) {
        self.rawValue = FilamentType.normalize(rawValue)
    }
    
    init(_ name: String) {
        self.init(rawValue: name)
    }
    
    init(from decoder: Decoder) throws {
        self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
    
    /// Older versions of this app stored and wrote "PLA Plus"
    private static func normalize(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.caseInsensitiveCompare("PLA Plus") == .orderedSame ? "PLA+" : trimmed
    }
    
    static let pla = FilamentType("PLA")
    static let plaPlus = FilamentType("PLA+")
    static let plaMatte = FilamentType("PLA Matte")
    static let plaSilk = FilamentType("PLA Silk")
    static let plaHighSpeed = FilamentType("PLA High Speed")
    static let plaGalaxy = FilamentType("PLA Galaxy")
    static let plaGlow = FilamentType("PLA Glow")
    static let plaMarble = FilamentType("PLA Marble")
    static let plaMetal = FilamentType("PLA Metal")
    static let plaSE = FilamentType("PLA SE")
    static let plaCF = FilamentType("PLA-CF")
    static let petg = FilamentType("PETG")
    static let petgCF = FilamentType("PETG-CF")
    static let abs = FilamentType("ABS")
    static let asa = FilamentType("ASA")
    static let tpu = FilamentType("TPU")
    static let pc = FilamentType("PC")
    static let peba = FilamentType("PEBA")
    static let nylon = FilamentType("Nylon")
    static let pva = FilamentType("PVA")
    static let hips = FilamentType("HIPS")
    
    /// Materials offered in pickers: the Android app's presets first, then its
    /// wider type list, then the names this app has always offered.
    /// Material names Anycubic's own tags and the ACE-RFID Android app use.
    /// The Anycubic slicer matches a tag to a filament preset by this name;
    /// other names sync to a user preset at best, and remote printing can
    /// then be refused with "no compatible filament".
    static let anycubicTypes: [FilamentType] = [
        .pla, .plaPlus, .plaMatte, .plaSilk, .plaHighSpeed, .plaGalaxy, .plaGlow,
        .plaMarble, .plaMetal, .plaSE, .plaCF, .petg, .petgCF, .abs, .asa, .tpu, .pc, .peba
    ]
    
    var isAnycubicType: Bool {
        Self.anycubicTypes.contains(self)
    }
    
    static let allCases: [FilamentType] = [
        .pla, .plaPlus, .plaMatte, .plaSilk, .plaHighSpeed, .plaGalaxy, .plaGlow,
        .plaMarble, .plaMetal, .plaSE, .plaCF, .petg, .petgCF, .abs, .asa, .tpu,
        .pc, .peba, .nylon, .pva, .hips
    ] + ["PA", "PA-CF", "PA-GF", "PA6-CF", "PAHT-CF", "PP", "PP-CF", "PET", "PET-CF",
         "PETG-GF", "PCTG", "PBT", "PPS", "PPS-CF", "ASA-CF", "BVOH"].map { FilamentType($0) }
    
    /// Picker options that always include `current`, even when it came from a tag
    static func options(including current: FilamentType) -> [FilamentType] {
        allCases.contains(current) || current.rawValue.isEmpty ? allCases : [current] + allCases
    }
}

// MARK: - Filament Brands
let filamentBrands = [
    "Anycubic", "eSUN", "Hatchbox", "Overture", "Sunlu",
    "Prusament", "Polymaker", "3DXTech", "ColorFabb", "MatterHackers",
    "Inland", "Atomic", "Push Plastic", "PolyLite", "Other"
]

/// Anycubic's own tags, and the Android app, store the brand as "AC"
enum TagBrand {
    static func tagValue(for brand: String) -> String {
        brand.caseInsensitiveCompare("Anycubic") == .orderedSame ? "AC" : brand
    }
    
    static func displayName(for tagValue: String) -> String {
        tagValue == "AC" ? "Anycubic" : tagValue
    }
}

// MARK: - Spool Sizes
enum SpoolSize: String, CaseIterable, Codable {
    case kg0_25 = "0.25 KG"
    case kg0_5 = "0.5 KG"
    case kg0_6 = "0.6 KG"
    case kg0_75 = "0.75 KG"
    case kg1 = "1 KG"
    case kg2 = "2 KG"
    case kg3 = "3 KG"
    case kg5 = "5 KG"
    
    var lengthInMeters: Int {
        switch self {
        case .kg0_25: return 82
        case .kg0_5: return 165
        case .kg0_6: return 198
        case .kg0_75: return 247
        case .kg1: return 330
        case .kg2: return 660
        case .kg3: return 990
        case .kg5: return 1650
        }
    }
    
    /// The tag stores filament as a length. Every size above uses 330 m per kg.
    static let metersPerKilogram = 330.0
    
    static func length(forGrams grams: Int) -> Int {
        Int((Double(grams) * metersPerKilogram / 1000.0).rounded())
    }
    
    static func grams(forLength meters: Int) -> Int {
        Int((Double(meters) * 1000.0 / metersPerKilogram).rounded())
    }
}

// MARK: - Temperature Settings
struct TemperatureSettings: Codable, Hashable {
    var extruderMin: Int
    var extruderMax: Int
    var bedMin: Int
    var bedMax: Int
    
    init(extruderMin: Int, extruderMax: Int, bedMin: Int, bedMax: Int) {
        self.extruderMin = extruderMin
        self.extruderMax = extruderMax
        self.bedMin = bedMin
        self.bedMax = bedMax
    }
    
    private init(_ extruderMin: Int, _ extruderMax: Int, _ bedMin: Int, _ bedMax: Int) {
        self.init(extruderMin: extruderMin, extruderMax: extruderMax, bedMin: bedMin, bedMax: bedMax)
    }
    
    /// Defaults taken from the Android app's material table. Nylon is the
    /// only entry it does not have.
    private static let defaults: [String: TemperatureSettings] = [
        "PLA": .init(190, 230, 50, 60),
        "PLA+": .init(205, 215, 50, 60),
        "PLA Matte": .init(190, 230, 55, 65),
        "PLA Silk": .init(200, 230, 55, 65),
        "PLA High Speed": .init(190, 230, 50, 60),
        "PLA Galaxy": .init(190, 230, 50, 60),
        "PLA Glow": .init(190, 230, 50, 60),
        "PLA Marble": .init(200, 230, 50, 60),
        "PLA Metal": .init(190, 230, 35, 60),
        "PLA SE": .init(190, 230, 55, 65),
        "PLA-CF": .init(210, 240, 45, 65),
        "PETG": .init(230, 250, 70, 90),
        "PETG-CF": .init(240, 270, 65, 75),
        "ABS": .init(220, 250, 90, 100),
        "ASA": .init(240, 280, 90, 100),
        "TPU": .init(210, 230, 25, 60),
        "PC": .init(260, 300, 100, 110),
        "PEBA": .init(225, 255, 45, 90),
        "HIPS": .init(230, 245, 80, 100),
        "PA": .init(220, 250, 70, 90),
        "PA-CF": .init(260, 280, 80, 100),
        "PVA": .init(215, 225, 45, 60),
        "PP": .init(225, 245, 80, 105),
        "PBT": .init(230, 250, 60, 70),
        "Nylon": .init(240, 260, 70, 90)
    ]
    
    static func defaultTemperatures(for type: FilamentType) -> TemperatureSettings {
        defaults[type.rawValue] ?? .init(185, 300, 45, 110)
    }
}

// MARK: - Filament Profile
struct FilamentProfile: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var brand: String
    var type: FilamentType
    var sku: String
    var temperatures: TemperatureSettings
    var isCustom: Bool
    /// The maker's product name, such as "PLA Basic", for library imports
    var productLine: String? = nil
    
    /// What the picker shows for this profile under its brand
    var lineName: String {
        productLine ?? type.rawValue
    }
    
    var displayName: String {
        "\(brand) \(lineName) \(sku)".trimmingCharacters(in: .whitespaces)
    }
}

// MARK: - Filament Database Manager
class FilamentDatabase: ObservableObject {
    @Published var profiles: [FilamentProfile] = []
    
    private static let profilesKey = "allFilamentProfiles"
    private static let seedVersionKey = "filamentProfileSeedVersion"
    /// Raise this when presets are added, and extend `addPresetsIntroduced(since:)`
    private static let currentSeedVersion = 2
    
    private let defaults: UserDefaults
    
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        loadProfiles()
    }
    
    private func loadProfiles() {
        if let data = defaults.data(forKey: Self.profilesKey),
           let savedProfiles = try? JSONDecoder().decode([FilamentProfile].self, from: data) {
            profiles = savedProfiles
            addPresetsIntroduced(since: defaults.integer(forKey: Self.seedVersionKey))
        } else {
            // First launch - every profile is editable and deletable
            profiles = Self.anycubicPresets() + Self.genericPresets()
            defaults.set(Self.currentSeedVersion, forKey: Self.seedVersionKey)
            saveProfiles()
        }
    }
    
    /// Gives existing users the Anycubic materials added after they installed,
    /// without bringing back anything they deleted from the original list.
    private func addPresetsIntroduced(since seedVersion: Int) {
        guard seedVersion < Self.currentSeedVersion else { return }
        
        let originalTypes: Set<FilamentType> = [.pla, .plaPlus, .abs, .petg, .tpu]
        let existing = Set(profiles.filter { TagBrand.tagValue(for: $0.brand) == "AC" }.map { $0.type })
        let additions = Self.anycubicPresets().filter {
            !originalTypes.contains($0.type) && !existing.contains($0.type)
        }
        profiles.append(contentsOf: additions)
        defaults.set(Self.currentSeedVersion, forKey: Self.seedVersionKey)
        saveProfiles()
    }
    
    /// The Android app's built-in materials, with its SKUs
    private static func anycubicPresets() -> [FilamentProfile] {
        let presets: [(FilamentType, String)] = [
            (.pla, "AHPLBK-101"), (.plaPlus, "AHPLPBK-102"), (.plaHighSpeed, "AHHSBK-103"),
            (.plaMatte, "HYGBK-102"), (.plaSilk, "AHSCWH-102"), (.plaGalaxy, ""),
            (.plaGlow, ""), (.plaMarble, ""), (.plaMetal, ""), (.plaSE, ""), (.plaCF, ""),
            (.petg, ""), (.petgCF, ""), (.abs, "SHABBK-102"), (.asa, ""),
            (.tpu, "STPBK-101"), (.pc, ""), (.peba, "")
        ]
        return presets.map { type, sku in
            FilamentProfile(name: "Anycubic \(type.rawValue)", brand: "Anycubic", type: type,
                            sku: sku, temperatures: .defaultTemperatures(for: type), isCustom: true)
        }
    }
    
    private static func genericPresets() -> [FilamentProfile] {
        let types: [FilamentType] = [.pla, .plaMatte, .plaPlus, .plaSilk, .abs, .petg,
                                     .tpu, .nylon, .asa, .pc, .pva, .hips]
        return types.map { type in
            FilamentProfile(name: "Generic \(type.rawValue)", brand: "Generic", type: type,
                            sku: "", temperatures: .defaultTemperatures(for: type), isCustom: true)
        }
    }
    
    func saveProfiles() {
        if let data = try? JSONEncoder().encode(profiles) {
            defaults.set(data, forKey: Self.profilesKey)
        }
    }
    
    func addProfile(_ profile: FilamentProfile) {
        var newProfile = profile
        newProfile.isCustom = true
        profiles.append(newProfile)
        saveProfiles()
    }
    
    func updateProfile(_ profile: FilamentProfile) {
        if let index = profiles.firstIndex(where: { $0.id == profile.id }) {
            profiles[index] = profile
            saveProfiles()
        }
    }
    
    func deleteProfile(_ profile: FilamentProfile) {
        profiles.removeAll { $0.id == profile.id }
        saveProfiles()
    }
    
    // MARK: Backup
    
    func exportData() -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return (try? encoder.encode(profiles)) ?? Data("[]".utf8)
    }
    
    /// Adds the profiles in a backup that are not already here, matching on
    /// brand, material and SKU. Returns how many were added.
    @discardableResult
    func importProfiles(from data: Data) throws -> Int {
        let incoming = try JSONDecoder().decode([FilamentProfile].self, from: data)
        var added = 0
        for var profile in incoming {
            let duplicate = profiles.contains {
                $0.brand == profile.brand && $0.type == profile.type && $0.sku == profile.sku
            }
            if duplicate { continue }
            if profiles.contains(where: { $0.id == profile.id }) {
                profile.id = UUID()
            }
            profiles.append(profile)
            added += 1
        }
        if added > 0 {
            saveProfiles()
        }
        return added
    }
}

// MARK: - RFID Tag Data Structure

/// The contents of a tag, field for field. Strings are held exactly as they
/// are stored, so the brand here is the tag value ("AC"), not the display name.
struct RFIDTagData {
    var sku: String
    var brand: String
    var material: String
    var color: Color
    var temperatures: TemperatureSettings
    /// Filament diameter in hundredths of a millimetre
    var diameter: Int = 175
    var lengthMeters: Int
    
    static let textFieldLength = 20
    static let aceTypeLength = 16
    
    /// Builds tag contents from a profile. `sku` and `lengthMeters` replace the
    /// profile's SKU and the spool size for this one write when given.
    init(profile: FilamentProfile, color: Color, spoolSize: SpoolSize,
         sku: String? = nil, lengthMeters: Int? = nil) {
        let override = sku?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.sku = override.isEmpty ? profile.sku : override
        self.brand = TagBrand.tagValue(for: profile.brand)
        self.material = profile.type.rawValue
        self.color = color
        self.temperatures = profile.temperatures
        self.lengthMeters = lengthMeters ?? spoolSize.lengthInMeters
    }
    
    init(sku: String, brand: String, material: String, color: Color,
         temperatures: TemperatureSettings, diameter: Int = 175, lengthMeters: Int) {
        self.sku = sku
        self.brand = brand
        self.material = material
        self.color = color
        self.temperatures = temperatures
        self.diameter = diameter
        self.lengthMeters = lengthMeters
    }
    
    /// The standard spool size this length corresponds to, if any
    var spoolSize: SpoolSize? {
        SpoolSize.allCases.first { $0.lengthInMeters == lengthMeters }
    }
    
    var summary: String {
        "\(TagBrand.displayName(for: brand)) \(material) \(sku)".trimmingCharacters(in: .whitespaces)
    }
    
    /// Encodes text into a fixed-size field, cutting on a character boundary
    /// so the following fields never shift.
    static func encodeText(_ text: String, length: Int = textFieldLength) -> [UInt8] {
        var field = [UInt8]()
        for character in text {
            let encoded = Array(String(character).utf8)
            if field.count + encoded.count > length { break }
            field.append(contentsOf: encoded)
        }
        return field + [UInt8](repeating: 0, count: length - field.count)
    }
    
    private static func littleEndian(_ value: Int) -> [UInt8] {
        let clamped = UInt16(clamping: value)
        return [UInt8(clamped & 0xFF), UInt8(clamped >> 8)]
    }
    
    private static func colorBytes(_ color: Color) -> (alpha: UInt8, red: UInt8, green: UInt8, blue: UInt8) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
        // getRed also handles grayscale colors, which only carry two components
        UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
        func byte(_ value: CGFloat) -> UInt8 {
            UInt8((min(max(value, 0), 1) * 255).rounded())
        }
        return (byte(a), byte(r), byte(g), byte(b))
    }
    
    // Convert to byte array for writing to NTAG
    func toBytes() -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: 144)
        
        // Page 4: Magic bytes
        bytes[0] = 0x7B  // 123 in decimal
        bytes[1] = 0x00
        bytes[2] = 0x65  // 101 in decimal
        bytes[3] = 0x00
        
        // Pages 5-9: SKU, pages 10-14: brand, pages 15-19: material (20 bytes each)
        bytes.replaceSubrange(4..<24, with: Self.encodeText(sku))
        bytes.replaceSubrange(24..<44, with: Self.encodeText(brand))
        // The material type is 16 bytes on genuine tags and in the Android app
        bytes.replaceSubrange(44..<64, with: Self.encodeText(material, length: Self.aceTypeLength) +
                                             [UInt8](repeating: 0, count: Self.textFieldLength - Self.aceTypeLength))
        
        // Page 20: Color (ABGR format)
        var rgb = Self.colorBytes(color)
        // Anycubic treats 0,0,0 as transparent, so black is stored as 1,1,1
        if rgb.red == 0 && rgb.green == 0 && rgb.blue == 0 {
            rgb.red = 1
            rgb.green = 1
            rgb.blue = 1
        }
        bytes[64] = rgb.alpha
        bytes[65] = rgb.blue
        bytes[66] = rgb.green
        bytes[67] = rgb.red
        
        // Page 24: Extruder temperature, page 29: bed temperature
        bytes.replaceSubrange(80..<82, with: Self.littleEndian(temperatures.extruderMin))
        bytes.replaceSubrange(82..<84, with: Self.littleEndian(temperatures.extruderMax))
        bytes.replaceSubrange(100..<102, with: Self.littleEndian(temperatures.bedMin))
        bytes.replaceSubrange(102..<104, with: Self.littleEndian(temperatures.bedMax))
        
        // Page 30: Diameter and length
        bytes.replaceSubrange(104..<106, with: Self.littleEndian(diameter))
        bytes.replaceSubrange(106..<108, with: Self.littleEndian(lengthMeters))
        
        // Page 31: Constant 1000, as the Android app writes it
        bytes[108] = 0xE8
        bytes[109] = 0x03
        bytes[110] = 0x00
        bytes[111] = 0x00
        
        return bytes
    }
    
    /// Parses the bytes read from a tag, starting at page 4. Returns nil for an empty tag.
    static func fromBytes(_ bytes: [UInt8]) -> RFIDTagData? {
        guard bytes.count >= 112 else { return nil }
        guard bytes[0] != 0x00 else { return nil }  // Empty tag
        
        func text(_ range: Range<Int>) -> String {
            let field = bytes[range].prefix { $0 != 0 }
            return String(decoding: field, as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        func number(_ offset: Int) -> Int {
            Int(UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8))
        }
        
        // Color is stored as ABGR, with black written as 1,1,1
        var red = bytes[67], green = bytes[66], blue = bytes[65]
        if red == 1 && green == 1 && blue == 1 {
            red = 0
            green = 0
            blue = 0
        }
        let color = Color(red: Double(red) / 255.0, green: Double(green) / 255.0,
                          blue: Double(blue) / 255.0, opacity: Double(bytes[64]) / 255.0)
        
        let diameter = number(104)
        return RFIDTagData(
            sku: text(4..<24),
            brand: text(24..<44),
            material: FilamentType(text(44..<64)).rawValue,
            color: color,
            temperatures: TemperatureSettings(extruderMin: number(80), extruderMax: number(82),
                                              bedMin: number(100), bedMax: number(102)),
            diameter: diameter == 0 ? 175 : diameter,
            lengthMeters: number(106)
        )
    }
    
    /// Finds the saved profile this tag belongs to. When the brand and
    /// material are new, a profile is built from the tag but not saved;
    /// `isSaved` is false and the caller decides whether to keep it.
    /// `exactSKU` is false when the profile was matched on brand and material
    /// only, so the tag's SKU is specific to this spool.
    func resolveProfile(in database: FilamentDatabase) -> (profile: FilamentProfile, exactSKU: Bool, isSaved: Bool) {
        let type = FilamentType(material)
        let displayBrand = TagBrand.displayName(for: brand)
        let candidates = database.profiles.filter {
            TagBrand.tagValue(for: $0.brand) == TagBrand.tagValue(for: brand) && $0.type == type
        }
        
        if var exact = candidates.first(where: { $0.sku == sku }) {
            exact.temperatures = temperatures
            return (exact, true, true)
        }
        if var close = candidates.first {
            close.temperatures = temperatures
            return (close, false, true)
        }
        
        let newProfile = FilamentProfile(
            name: "\(displayBrand) \(type.rawValue) \(sku)".trimmingCharacters(in: .whitespaces),
            brand: displayBrand, type: type, sku: sku, temperatures: temperatures, isCustom: true
        )
        return (newProfile, true, false)
    }
    
    /// The next SKU in a numbered series: "SPOOL-009" becomes "SPOOL-010".
    /// Returns nil when the SKU does not end in a number.
    static func nextSKU(after sku: String) -> String? {
        let digits = sku.reversed().prefix { $0.isASCII && $0.isNumber }
        guard !digits.isEmpty, let number = UInt64(String(digits.reversed())) else { return nil }
        let (next, overflow) = number.addingReportingOverflow(1)
        guard !overflow else { return nil }
        let prefix = sku.dropLast(digits.count)
        let text = String(next)
        let padding = String(repeating: "0", count: max(0, digits.count - text.count))
        return prefix + padding + text
    }

}

extension Color {
    /// Parses "#RRGGBB" or "RRGGBB"
    init?(hexRGB: String) {
        let digits = hexRGB.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "#", with: "")
        guard digits.count == 6, let value = UInt32(digits, radix: 16) else { return nil }
        self.init(red: Double((value >> 16) & 0xFF) / 255.0,
                  green: Double((value >> 8) & 0xFF) / 255.0,
                  blue: Double(value & 0xFF) / 255.0)
    }
    
    var alphaComponent: Double {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        return Double(min(max(a, 0), 1))
    }
    
    /// "#RRGGBB", for labels and VoiceOver
    var hexRGB: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        func byte(_ value: CGFloat) -> Int { Int((min(max(value, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(r), byte(g), byte(b))
    }
}
