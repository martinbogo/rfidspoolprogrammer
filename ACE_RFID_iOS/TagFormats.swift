//
//  TagFormats.swift
//  Spool Programmer
//
//  The tag formats this app can write, and how to tell them apart on read
//

import SwiftUI

enum TagFormat: String, CaseIterable, Codable, Identifiable {
    case ace
    case openSpool
    case openTag3D
    case tigerTag
    case elegoo
    
    var id: String { rawValue }
    
    var displayName: String {
        switch self {
        case .ace: return "Anycubic ACE"
        case .openSpool: return "OpenSpool"
        case .openTag3D: return "OpenTag3D"
        case .tigerTag: return "TigerTag"
        case .elegoo: return "Elegoo"
        }
    }
    
    /// Short name for lists and labels
    var shortName: String {
        switch self {
        case .ace: return "ACE"
        case .openSpool: return "OpenSpool"
        case .openTag3D: return "OpenTag3D"
        case .tigerTag: return "TigerTag"
        case .elegoo: return "Elegoo"
        }
    }
    
    /// Formats stored as an NDEF message, which need a capability container
    var isNDEF: Bool {
        switch self {
        case .openSpool, .openTag3D: return true
        case .ace, .tigerTag, .elegoo: return false
        }
    }
    
    /// Formats with a working encoder, offered in the format picker
    static var writable: [TagFormat] {
        allCases.filter { TagCodec.canEncode($0) }
    }
}

enum TagCodecError: LocalizedError, Equatable {
    case unsupported(TagFormat)
    case tooLarge(needed: Int, available: Int)
    case invalid(String)
    
    var errorDescription: String? {
        switch self {
        case .unsupported(let format): return String(localized: "\(format.displayName) is not supported yet")
        case .tooLarge(let needed, let available): return String(localized: "Tag too small: needs \(needed) bytes, has \(available)")
        case .invalid(let reason): return reason
        }
    }
}

enum TagCodec {
    /// Bytes this app writes for the ACE format: pages 4 through 31
    static let aceWrittenBytes = 112
    
    static func canEncode(_ format: TagFormat) -> Bool {
        true
    }
    
    /// Tag memory to write from page 4, padded to whole pages
    static func encode(_ data: RFIDTagData, as format: TagFormat) throws -> [UInt8] {
        switch format {
        case .ace:
            return Array(data.toBytes().prefix(aceWrittenBytes))
        case .openSpool:
            return try OpenSpoolCodec.encode(data)
        case .openTag3D:
            return try OpenTag3DCodec.encode(data)
        case .tigerTag:
            return try TigerTagCodec.encode(data)
        case .elegoo:
            return try ElegooCodec.encode(data)
        }
    }
    
    /// Works out which format tag memory (read from page 4) is in
    static func decode(_ memory: [UInt8]) -> (format: TagFormat, data: RFIDTagData)? {
        if memory.count >= 4, memory[0] == 0x7B, memory[1] == 0x00, memory[2] == 0x65, memory[3] == 0x00,
           let data = RFIDTagData.fromBytes(memory) {
            return (.ace, data)
        }
        if let data = TigerTagCodec.decode(memory) {
            return (.tigerTag, data)
        }
        // Checked before NDEF: factory Elegoo tags also carry a URI record
        if let data = ElegooCodec.decode(memory) {
            return (.elegoo, data)
        }
        if let records = try? NDEF.records(inTagMemory: memory) {
            if let data = OpenTag3DCodec.decode(records) {
                return (.openTag3D, data)
            }
            if let data = OpenSpoolCodec.decode(records) {
                return (.openSpool, data)
            }
        }
        return nil
    }
    
    /// How many bytes from page 4 must be read to decode this tag. The first
    /// read covers 144 bytes; an NDEF message can be longer.
    static func bytesToRead(startingWith memory: [UInt8]) -> Int? {
        var i = 0
        while i + 1 < memory.count {
            switch memory[i] {
            case 0x00:
                i += 1
                continue
            case 0x01, 0x02, 0x03, 0xFD:
                var length = Int(memory[i + 1])
                var start = i + 2
                if length == 0xFF {
                    guard i + 3 < memory.count else { return nil }
                    length = Int(memory[i + 2]) << 8 | Int(memory[i + 3])
                    start = i + 4
                }
                if memory[i] == 0x03 {
                    return start + length + 1  // through the terminator
                }
                i = start + length
            default:
                return nil
            }
        }
        return nil
    }
}

// MARK: - Shared helpers

enum FormatHelpers {
    static func rgba(_ color: Color) -> [UInt8] {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
        UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
        func byte(_ value: CGFloat) -> UInt8 { UInt8((min(max(value, 0), 1) * 255).rounded()) }
        return [byte(r), byte(g), byte(b), byte(a)]
    }
    
    static func color(_ r: UInt8, _ g: UInt8, _ b: UInt8, _ a: UInt8 = 255) -> Color {
        Color(red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255, opacity: Double(a) / 255)
    }
    
    static func uint16(_ value: Int) -> [UInt8] {
        let v = UInt16(clamping: value)
        return [UInt8(v >> 8), UInt8(v & 0xFF)]
    }
    
    static func readUInt(_ bytes: [UInt8], _ offset: Int, _ length: Int) -> Int {
        guard offset + length <= bytes.count else { return 0 }
        return bytes[offset..<offset + length].reduce(0) { $0 << 8 | Int($1) }
    }
    
    static func text(_ bytes: [UInt8], _ range: Range<Int>) -> String {
        guard range.upperBound <= bytes.count else { return "" }
        let field = bytes[range].prefix { $0 != 0 }
        return String(decoding: field, as: UTF8.self).trimmingCharacters(in: .whitespaces)
    }
    
    /// Splits "PLA Silk" into ("PLA", "Silk"), "PETG-CF" into ("PETG", "CF"),
    /// "PLA+" into ("PLA", "+")
    static func split(_ material: String) -> (base: String, modifier: String) {
        let trimmed = material.trimmingCharacters(in: .whitespaces)
        guard let index = trimmed.firstIndex(where: { $0 == " " || $0 == "-" || $0 == "+" }) else {
            return (trimmed, "")
        }
        let base = String(trimmed[..<index])
        var rest = String(trimmed[index...])
        if rest.first == " " || rest.first == "-" { rest.removeFirst() }
        return (base, rest.trimmingCharacters(in: .whitespaces))
    }
    
    /// Inverse of `split`
    static func join(_ base: String, _ modifier: String) -> String {
        if modifier.isEmpty { return base }
        if modifier.hasPrefix("+") { return base + modifier }
        if ["CF", "GF", "AF"].contains(modifier.uppercased()) { return "\(base)-\(modifier)" }
        return "\(base) \(modifier)"
    }
    
    static func temperatures(min: Int, max: Int, bedMin: Int, bedMax: Int, material: String) -> TemperatureSettings {
        let defaults = TemperatureSettings.defaultTemperatures(for: FilamentType(material))
        return TemperatureSettings(extruderMin: min > 0 ? min : defaults.extruderMin,
                                   extruderMax: max > 0 ? max : defaults.extruderMax,
                                   bedMin: bedMin > 0 ? bedMin : defaults.bedMin,
                                   bedMax: bedMax > 0 ? bedMax : defaults.bedMax)
    }
    
    /// Density in g/cm³ for formats that require one, from the TigerTag table
    static func density(for material: String) -> Double {
        let candidates = [material, split(material).base]
        for name in candidates {
            if let match = TigerTagTables.materials.first(where: { $0.label.caseInsensitiveCompare(name) == .orderedSame }),
               match.density > 0 {
                return match.density
            }
        }
        return FilamentType(material) == .nylon ? 1.14 : 1.24
    }
}

// MARK: - OpenSpool

/// One NDEF record of type application/json with seven keys.
/// Source: github.com/spuder/OpenSpool README and firmware.
enum OpenSpoolCodec {
    static let mimeType = "application/json"
    
    static func encode(_ data: RFIDTagData) throws -> [UInt8] {
        let rgba = FormatHelpers.rgba(data.color)
        var hex = String(format: "%02X%02X%02X", rgba[0], rgba[1], rgba[2])
        if rgba[3] < 255 {
            hex += String(format: "%02X", rgba[3])
        }
        // Key order and string values as in the README example
        let pairs: [(String, String)] = [
            ("protocol", "openspool"),
            ("version", "1.0"),
            ("type", data.material),
            ("color_hex", hex),
            ("brand", TagBrand.displayName(for: data.brand)),
            ("min_temp", String(data.temperatures.extruderMin)),
            ("max_temp", String(data.temperatures.extruderMax))
        ]
        let encoder = JSONEncoder()
        let body = try pairs.map { key, value -> String in
            let quoted = String(decoding: try encoder.encode(value), as: UTF8.self)
            return "\"\(key)\":\(quoted)"
        }.joined(separator: ",")
        let record = NDEFRecord.mime(mimeType, payload: Array("{\(body)}".utf8))
        // The reference firmware only reads the one-byte TLV length form
        guard NDEF.encode([record]).count < 0xFF else {
            throw TagCodecError.invalid(String(localized: "Brand or type too long for OpenSpool"))
        }
        return NDEF.tagMemory(for: [record])
    }
    
    static func decode(_ records: [NDEFRecord]) -> RFIDTagData? {
        guard let record = records.first(where: { $0.mimeType == mimeType }),
              let object = try? JSONSerialization.jsonObject(with: Data(record.payload)) as? [String: Any],
              (object["protocol"] as? String) == "openspool" else { return nil }
        
        func number(_ key: String) -> Int {
            if let value = object[key] as? NSNumber { return value.intValue }
            if let value = object[key] as? String { return Int(Double(value) ?? 0) }
            return 0
        }
        
        let material = (object["type"] as? String) ?? ""
        var hex = ((object["color_hex"] as? String) ?? "").replacingOccurrences(of: "#", with: "")
        var alpha: UInt8 = 255
        if hex.count == 8, let a = UInt8(hex.suffix(2), radix: 16) {
            alpha = a
            hex = String(hex.prefix(6))
        }
        let value = UInt32(hex, radix: 16) ?? 0
        let color = FormatHelpers.color(UInt8((value >> 16) & 0xFF), UInt8((value >> 8) & 0xFF), UInt8(value & 0xFF), alpha)
        
        return RFIDTagData(sku: "", brand: (object["brand"] as? String) ?? "", material: FilamentType(material).rawValue,
                           color: color,
                           temperatures: FormatHelpers.temperatures(min: number("min_temp"), max: number("max_temp"),
                                                                    bedMin: 0, bedMax: 0, material: material),
                           lengthMeters: SpoolSize.kg1.lengthInMeters)
    }
}

// MARK: - OpenTag3D

/// One NDEF record of type application/opentag3d holding a 224-byte map.
/// Source: opentag3d.info/spec, spec.json version 2.004.
enum OpenTag3DCodec {
    static let mimeType = "application/opentag3d"
    static let version = 2004
    static let payloadLength = 0xE0
    
    /// Modifiers longer than the 5-byte field, abbreviated both ways
    private static let abbreviations = ["High Speed": "HS", "Galaxy": "Galxy", "Marble": "Marbl"]
    
    static func encode(_ data: RFIDTagData) throws -> [UInt8] {
        var p = [UInt8](repeating: 0, count: payloadLength)
        func put(_ bytes: [UInt8], at offset: Int) {
            p.replaceSubrange(offset..<offset + bytes.count, with: bytes)
        }
        func temp(_ celsius: Int) -> UInt8 { UInt8(clamping: Int((Double(celsius) / 5).rounded())) }
        
        let parts = FormatHelpers.split(data.material)
        let modifier = abbreviations[parts.modifier] ?? parts.modifier
        let t = data.temperatures
        
        put(FormatHelpers.uint16(version), at: 0x00)
        put(RFIDTagData.encodeText(parts.base, length: 5), at: 0x02)
        put(RFIDTagData.encodeText(modifier, length: 5), at: 0x07)
        put(RFIDTagData.encodeText(TagBrand.displayName(for: data.brand), length: 16), at: 0x0C)
        put(FormatHelpers.rgba(data.color), at: 0x3C)
        put(RFIDTagData.encodeText(data.sku, length: 16), at: 0x6C)
        put(FormatHelpers.uint16(data.diameter * 10), at: 0x8C)               // micrometres
        p[0x90] = temp((t.extruderMin + t.extruderMax) / 2)
        p[0x91] = temp(t.extruderMin)
        p[0x92] = temp(t.extruderMax)
        p[0x93] = 0                                                            // no heated chamber
        p[0x94] = temp((t.bedMin + t.bedMax) / 2)
        p[0x95] = temp(t.bedMin)
        p[0x96] = temp(t.bedMax)
        put(FormatHelpers.uint16(Int((FormatHelpers.density(for: data.material) * 1000).rounded())), at: 0x9C)
        put(FormatHelpers.uint16(SpoolSize.grams(forLength: data.lengthMeters)), at: 0x9E)
        
        return NDEF.tagMemory(for: [NDEFRecord.mime(mimeType, payload: p)])
    }
    
    static func decode(_ records: [NDEFRecord]) -> RFIDTagData? {
        guard let record = records.first(where: { $0.mimeType == mimeType }) else { return nil }
        // Missing bytes count as zero
        let p = record.payload + [UInt8](repeating: 0, count: max(0, payloadLength - record.payload.count))
        let tagVersion = FormatHelpers.readUInt(p, 0x00, 2)
        // A newer major version must not be parsed
        guard tagVersion / 1000 <= version / 1000 else { return nil }
        
        let base = FormatHelpers.text(p, 0x02..<0x07)
        let rawModifier = FormatHelpers.text(p, 0x07..<0x0C)
        let modifier = abbreviations.first(where: { $0.value == rawModifier })?.key ?? rawModifier
        let material = FilamentType(FormatHelpers.join(base, modifier)).rawValue
        
        func temp(_ offset: Int) -> Int { Int(p[offset]) * 5 }
        let target = temp(0x90), bedTarget = temp(0x94)
        let temps = FormatHelpers.temperatures(
            min: p[0x91] > 0 ? temp(0x91) : target, max: p[0x92] > 0 ? temp(0x92) : target,
            bedMin: p[0x95] > 0 ? temp(0x95) : bedTarget, bedMax: p[0x96] > 0 ? temp(0x96) : bedTarget,
            material: material)
        
        let micrometres = FormatHelpers.readUInt(p, 0x8C, 2)
        let grams = FormatHelpers.readUInt(p, 0x9E, 2)
        return RFIDTagData(sku: FormatHelpers.text(p, 0x6C..<0x7C),
                           brand: FormatHelpers.text(p, 0x0C..<0x1C),
                           material: material,
                           color: FormatHelpers.color(p[0x3C], p[0x3D], p[0x3E], p[0x3F]),
                           temperatures: temps,
                           diameter: micrometres > 0 ? micrometres / 10 : 175,
                           lengthMeters: SpoolSize.length(forGrams: grams > 0 ? grams : 1000))
    }
}

// MARK: - TigerTag

/// Raw pages 0x04 to 0x27, big endian, with IDs from the TigerTag database.
/// Source: github.com/TigerTag-Project/TigerTag-RFID-Guide README and database.
enum TigerTagCodec {
    static let standardID: UInt32 = 0x5BF5_9264
    static let plusID: UInt32 = 0xBC0F_CB97
    static let length = 144
    private static let genericBrand: UInt16 = 65535
    private static let filamentType: UInt8 = 0x8E
    private static let grams: UInt8 = 21
    
    /// Our modifier names and the TigerTag aspect labels they correspond to
    private static let aspectNames = ["Matte": "Matt", "Glow": "Glow in the Dark", "Galaxy": "Glitter",
                                      "Silk": "Silk", "Metal": "Metal", "Marble": "Marble",
                                      "Translucent": "Translucent", "Wood": "Wood"]
    
    private static func material(named name: String) -> TigerTagTables.Material? {
        TigerTagTables.materials.first { $0.label.caseInsensitiveCompare(name) == .orderedSame }
    }
    
    /// TigerTag material and aspect for one of our material names
    static func ids(for materialName: String) -> (material: TigerTagTables.Material, aspect: UInt8)? {
        let name = FilamentType(materialName) == .nylon ? "PA" : materialName
        if let exact = material(named: name) {
            return (exact, 0)
        }
        let parts = FormatHelpers.split(name)
        if let baseMatch = material(named: parts.base) ?? material(named: parts.base + "+") {
            if let label = aspectNames[parts.modifier],
               let aspect = TigerTagTables.aspects.first(where: { $0.value == label })?.key {
                return (baseMatch, aspect)
            }
            return (baseMatch, 0)
        }
        return nil
    }
    
    static func encode(_ data: RFIDTagData, now: Date = Date()) throws -> [UInt8] {
        guard let ids = ids(for: data.material) else {
            throw TagCodecError.invalid(String(localized: "TigerTag has no material ID for \(data.material)"))
        }
        var b = [UInt8](repeating: 0, count: length)
        func put(_ bytes: [UInt8], at offset: Int) { b.replaceSubrange(offset..<offset + bytes.count, with: bytes) }
        func u32(_ v: UInt32) -> [UInt8] { [UInt8(v >> 24), UInt8((v >> 16) & 0xFF), UInt8((v >> 8) & 0xFF), UInt8(v & 0xFF)] }
        func u24(_ v: Int) -> [UInt8] { let c = min(max(v, 0), 0xFFFFFF); return [UInt8(c >> 16), UInt8((c >> 8) & 0xFF), UInt8(c & 0xFF)] }
        
        let brandName = TagBrand.displayName(for: data.brand)
        let brandID = TigerTagTables.brands.first { $0.value.caseInsensitiveCompare(brandName) == .orderedSame }?.key ?? genericBrand
        let weight = SpoolSize.grams(forLength: data.lengthMeters)
        let t = data.temperatures
        let epoch2000 = Date(timeIntervalSince1970: 946_684_800)
        
        put(u32(standardID), at: 0)
        put(u32(0xFFFF_FFFF), at: 4)                       // standard TigerTag, no product ID
        put(FormatHelpers.uint16(Int(ids.material.id)), at: 8)
        b[10] = ids.aspect
        b[11] = 0
        b[12] = filamentType
        b[13] = data.diameter >= 250 ? 0xDD : 0x38           // 2.85 mm or 1.75 mm
        put(FormatHelpers.uint16(Int(brandID)), at: 14)
        put(FormatHelpers.rgba(data.color), at: 16)
        put(u24(weight), at: 20)
        b[23] = grams
        put(FormatHelpers.uint16(t.extruderMin), at: 24)
        put(FormatHelpers.uint16(t.extruderMax), at: 26)
        b[28] = ids.material.dryTemp
        b[29] = ids.material.dryTime
        b[30] = UInt8(clamping: t.bedMin)
        b[31] = UInt8(clamping: t.bedMax)
        put(u32(UInt32(clamping: Int(max(0, now.timeIntervalSince(epoch2000))))), at: 32)
        put(RFIDTagData.encodeText(data.sku, length: 28), at: 48)
        put(u24(weight), at: 76)                             // available = full spool
        // Bytes 80 to 143 stay zero: an unsigned tag
        return b
    }
    
    static func decode(_ b: [UInt8]) -> RFIDTagData? {
        guard b.count >= 80 else { return nil }
        let magic = UInt32(FormatHelpers.readUInt(b, 0, 4))
        guard magic == standardID || magic == plusID, b[12] == filamentType else { return nil }
        
        let materialID = UInt16(FormatHelpers.readUInt(b, 8, 2))
        let label = TigerTagTables.materials.first { $0.id == materialID }?.label ?? ""
        var material = label
        if let aspect = TigerTagTables.aspects[b[10]],
           let ours = aspectNames.first(where: { $0.value == aspect })?.key,
           !label.localizedCaseInsensitiveContains(ours) {
            material = "\(label) \(ours)"
        }
        
        let brand = TigerTagTables.brands[UInt16(FormatHelpers.readUInt(b, 14, 2))] ?? ""
        func grams(_ offset: Int) -> Int {
            let value = FormatHelpers.readUInt(b, offset, 3)
            switch b[23] {
            case 35: return value * 1000   // kg
            case 10: return value / 1000   // mg
            default: return value
            }
        }
        let available = grams(76)
        let amount = available > 0 ? available : grams(20)
        
        return RFIDTagData(sku: FormatHelpers.text(b, 48..<76),
                           brand: brand == "Generic" ? "" : brand,
                           material: FilamentType(material).rawValue,
                           color: FormatHelpers.color(b[16], b[17], b[18], b[19]),
                           temperatures: FormatHelpers.temperatures(
                               min: FormatHelpers.readUInt(b, 24, 2), max: FormatHelpers.readUInt(b, 26, 2),
                               bedMin: Int(b[30]), bedMax: Int(b[31]), material: material),
                           diameter: b[13] == 0xDD ? 285 : 175,
                           lengthMeters: SpoolSize.length(forGrams: amount > 0 ? amount : 1000))
    }
}

// MARK: - Elegoo

/// Pages 16 to 24 as written by the DnG-Crafts ELG-RFID app. Reverse
/// engineered; only PLA has been confirmed against a real spool.
enum ElegooCodec {
    static let header: [UInt8] = [0x36, 0xEE, 0xEE, 0xEE]
    /// Bytes from page 4 through page 24
    static let length = 84
    
    /// Base types in the order of the app's filamentTypes array (page 19 byte 0)
    static let types = ["PLA", "PETG", "ABS", "TPU", "PA", "CPE", "PC", "PVA", "ASA", "BVOH", "EVA", "HIPS", "PP", "PPA", "PPS"]
    
    /// (type, subtype id, name) from the app's subtype table
    static let subtypes: [(type: String, id: UInt8, name: String)] = [
        ("PLA", 0, "PLA"), ("PLA", 1, "PLA+"), ("PLA", 2, "PLA PRO"), ("PLA", 3, "PLA Silk"), ("PLA", 4, "PLA-CF"),
        ("PLA", 6, "PLA Matte"), ("PLA", 8, "PLA Wood"), ("PLA", 9, "PLA Basic"), ("PLA", 10, "RAPID PLA+"),
        ("PLA", 11, "PLA Marble"), ("PLA", 12, "PLA Galaxy"), ("PLA", 13, "PLA Red Copper"),
        ("PETG", 0, "PETG"), ("PETG", 1, "PETG-CF"), ("PETG", 2, "PETG-GF"), ("PETG", 3, "PETG PRO"),
        ("PETG", 4, "PETG Translucent"), ("PETG", 5, "RAPID PETG"),
        ("ABS", 0, "ABS"), ("TPU", 1, "TPU 95A"), ("TPU", 2, "RAPID TPU 95A"), ("PA", 0, "PAHT-CF"),
        ("CPE", 0, "CPE"), ("PC", 0, "PC"), ("PC", 2, "PC-FR"), ("PVA", 0, "PVA"), ("ASA", 0, "ASA"),
        ("BVOH", 0, "BVOH"), ("EVA", 0, "EVA"), ("HIPS", 0, "HIPS"), ("PP", 0, "PP"), ("PPA", 0, "PPA"), ("PPS", 0, "PPS")
    ]
    
    /// Each letter's decimal ASCII code read as hex digits: "P" (80) is 0x80
    static func encodeMaterial(_ name: String) -> [UInt8] {
        let codes = name.unicodeScalars.suffix(4).map { UInt8(String($0.value), radix: 16) ?? 0 }
        return [UInt8](repeating: 0, count: 4 - codes.count) + codes
    }
    
    static func decodeMaterial(_ bytes: ArraySlice<UInt8>) -> String {
        String(bytes.filter { $0 != 0 }.compactMap { byte -> Character? in
            guard let code = UInt32(String(byte, radix: 16)), let scalar = UnicodeScalar(code) else { return nil }
            return Character(scalar)
        })
    }
    
    static func ids(for materialName: String) -> (type: Int, subtype: UInt8)? {
        let name = FilamentType(materialName) == .nylon ? "PA" : materialName
        if let match = subtypes.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }),
           let index = types.firstIndex(of: match.type) {
            return (index, match.id)
        }
        let base = FormatHelpers.split(name).base.uppercased()
        guard let index = types.firstIndex(of: base) else { return nil }
        let first = subtypes.first { $0.type == base }?.id ?? 0
        return (index, first)
    }
    
    static func encode(_ data: RFIDTagData) throws -> [UInt8] {
        guard let ids = ids(for: data.material) else {
            throw TagCodecError.invalid(String(localized: "Elegoo has no material code for \(data.material)"))
        }
        let rgba = FormatHelpers.rgba(data.color)
        let t = data.temperatures
        var b = [UInt8](repeating: 0, count: length)   // pages 4 to 15 cleared, as the Android app does
        b.replaceSubrange(48..<52, with: header)
        b.replaceSubrange(52..<56, with: [0xEE, 0x00, 0x00, 0x00])
        b.replaceSubrange(56..<60, with: encodeMaterial(types[ids.type]))
        b.replaceSubrange(60..<64, with: [UInt8(ids.type), ids.subtype, 0, 0])
        b.replaceSubrange(64..<68, with: [rgba[0], rgba[1], rgba[2], 0xFF])
        b.replaceSubrange(68..<72, with: FormatHelpers.uint16(t.extruderMin) + FormatHelpers.uint16(t.extruderMax))
        b.replaceSubrange(76..<80, with: FormatHelpers.uint16(data.diameter) +
                                         FormatHelpers.uint16(SpoolSize.grams(forLength: data.lengthMeters)))
        b.replaceSubrange(80..<84, with: [0x00, 0x36, 0xC8, 0x00])
        return b
    }
    
    static func decode(_ b: [UInt8]) -> RFIDTagData? {
        guard b.count >= length, Array(b[48..<52]) == header else { return nil }
        let base = decodeMaterial(b[56..<60])
        let name = subtypes.first { $0.type == base && $0.id == b[61] }?.name ?? base
        let grams = FormatHelpers.readUInt(b, 78, 2)
        return RFIDTagData(sku: "", brand: "Elegoo", material: FilamentType(name).rawValue,
                           color: FormatHelpers.color(b[64], b[65], b[66]),
                           temperatures: FormatHelpers.temperatures(
                               min: FormatHelpers.readUInt(b, 68, 2), max: FormatHelpers.readUInt(b, 70, 2),
                               bedMin: 0, bedMax: 0, material: name),
                           diameter: 175,
                           lengthMeters: SpoolSize.length(forGrams: grams > 0 ? grams : 1000))
    }
}
