//
//  ACE_RFID_iOSTests.swift
//  Spool Programmer
//
//  Tag encoding, naming parity with the ACE-RFID Android app, and profile storage
//

import XCTest
import SwiftUI
@testable import SpoolProgrammer

final class ACE_RFID_iOSTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suiteName = "SpoolProgrammerTests"
    
    override func setUp() {
        super.setUp()
        UserDefaults.standard.removePersistentDomain(forName: suiteName)
        defaults = UserDefaults(suiteName: suiteName)
    }
    
    override func tearDown() {
        UserDefaults.standard.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }
    
    private func hex(_ bytes: ArraySlice<UInt8>) -> String {
        bytes.map { String(format: "%02X", $0) }.joined(separator: " ")
    }
    
    private func profile(_ brand: String, _ type: FilamentType, _ sku: String) -> FilamentProfile {
        FilamentProfile(name: "\(brand) \(type.rawValue)", brand: brand, type: type, sku: sku,
                        temperatures: .defaultTemperatures(for: type), isCustom: true)
    }
    
    // MARK: - Tag layout
    
    /// The example tag documented in the ACE-RFID README
    func testMatchesReferenceTag() {
        var reference = profile("Anycubic", .pla, "AHPLLB-103")
        reference.temperatures = TemperatureSettings(extruderMin: 200, extruderMax: 210, bedMin: 50, bedMax: 60)
        let bytes = RFIDTagData(profile: reference, color: Color(red: 0, green: 1, blue: 0), spoolSize: .kg1).toBytes()
        
        XCTAssertEqual(bytes.count, 144)
        XCTAssertEqual(hex(bytes[0..<4]), "7B 00 65 00")
        XCTAssertEqual(hex(bytes[4..<16]), "41 48 50 4C 4C 42 2D 31 30 33 00 00")
        XCTAssertEqual(hex(bytes[24..<28]), "41 43 00 00", "Anycubic is stored as AC")
        XCTAssertEqual(hex(bytes[44..<48]), "50 4C 41 00")
        XCTAssertEqual(hex(bytes[64..<68]), "FF 00 FF 00", "Color is ABGR")
        XCTAssertEqual(hex(bytes[80..<84]), "C8 00 D2 00")
        XCTAssertEqual(hex(bytes[100..<104]), "32 00 3C 00")
        XCTAssertEqual(hex(bytes[104..<108]), "AF 00 4A 01")
        XCTAssertEqual(hex(bytes[108..<112]), "E8 03 00 00")
    }
    
    func testBlackIsStoredAsNearBlack() {
        let bytes = RFIDTagData(profile: profile("Generic", .pla, ""), color: .black, spoolSize: .kg1).toBytes()
        XCTAssertEqual(hex(bytes[64..<68]), "FF 01 01 01")
        XCTAssertEqual(RFIDTagData.fromBytes(bytes)?.toBytes(), bytes)
    }
    
    func testGrayscaleColorEncodes() {
        let bytes = RFIDTagData(profile: profile("Generic", .pla, ""), color: .white, spoolSize: .kg1).toBytes()
        XCTAssertEqual(hex(bytes[64..<68]), "FF FF FF FF")
    }
    
    func testNonASCIITextKeepsLayout() {
        let data = RFIDTagData(sku: String(repeating: "É", count: 20), brand: "Brändé", material: "PETG-CF",
                               color: .red, temperatures: .defaultTemperatures(for: .petgCF), lengthMeters: 120)
        let bytes = data.toBytes()
        XCTAssertEqual(bytes.count, 144)
        XCTAssertEqual(String(decoding: bytes[44..<51], as: UTF8.self), "PETG-CF")
        XCTAssertEqual(RFIDTagData.fromBytes(bytes)?.sku, String(repeating: "É", count: 10))
    }
    
    func testTextFieldIsAlwaysTwentyBytes() {
        for text in ["", "A", String(repeating: "X", count: 40), "日本語のフィラメント名前です"] {
            XCTAssertEqual(RFIDTagData.encodeText(text).count, 20)
        }
    }
    
    func testEmptyAndShortTagsAreRejected() {
        XCTAssertNil(RFIDTagData.fromBytes([UInt8](repeating: 0, count: 144)))
        XCTAssertNil(RFIDTagData.fromBytes([0x7B, 0x00]))
    }
    
    func testRoundTripEverySpoolSizeAndMaterial() {
        for size in SpoolSize.allCases {
            for type in FilamentType.allCases {
                let written = RFIDTagData(profile: profile("Sunlu", type, "S-1"), color: .orange, spoolSize: size)
                let read = RFIDTagData.fromBytes(written.toBytes())
                XCTAssertEqual(read?.material, type.rawValue)
                XCTAssertEqual(read?.spoolSize, size)
                XCTAssertEqual(read?.temperatures, written.temperatures)
            }
        }
    }
    
    // MARK: - Naming parity
    
    func testPLAPlusIsWrittenLikeAndroid() {
        let bytes = RFIDTagData(profile: profile("Anycubic", .plaPlus, ""), color: .blue, spoolSize: .kg1).toBytes()
        XCTAssertEqual(String(decoding: bytes[44..<48], as: UTF8.self), "PLA+")
    }
    
    func testLegacyPLAPlusNameIsUnderstood() throws {
        let decoded = try JSONDecoder().decode([FilamentType].self, from: Data(#"["PLA Plus","Odd-X"]"#.utf8))
        XCTAssertEqual(decoded[0], .plaPlus)
        XCTAssertEqual(decoded[1].rawValue, "Odd-X", "Unknown materials are kept, not turned into PLA")
        XCTAssertEqual(String(data: try JSONEncoder().encode([FilamentType.plaPlus]), encoding: .utf8), #"["PLA+"]"#)
        
        var old = RFIDTagData(profile: profile("Anycubic", .pla, ""), color: .blue, spoolSize: .kg1).toBytes()
        old.replaceSubrange(44..<64, with: RFIDTagData.encodeText("PLA Plus"))
        XCTAssertEqual(RFIDTagData.fromBytes(old)?.material, "PLA+")
    }
    
    func testBrandMapping() {
        XCTAssertEqual(TagBrand.tagValue(for: "Anycubic"), "AC")
        XCTAssertEqual(TagBrand.tagValue(for: "Sunlu"), "Sunlu")
        XCTAssertEqual(TagBrand.displayName(for: "AC"), "Anycubic")
    }
    
    func testAndroidSpoolLengths() {
        XCTAssertEqual(SpoolSize.kg1.lengthInMeters, 330)
        XCTAssertEqual(SpoolSize.kg0_75.lengthInMeters, 247)
        XCTAssertEqual(SpoolSize.kg0_6.lengthInMeters, 198)
        XCTAssertEqual(SpoolSize.kg0_5.lengthInMeters, 165)
        XCTAssertEqual(SpoolSize.kg0_25.lengthInMeters, 82)
    }
    
    // MARK: - Per-write data
    
    func testSKUOverrideAndCustomLength() {
        let base = profile("Sunlu", .petg, "PROFILE")
        let custom = RFIDTagData(profile: base, color: .blue, spoolSize: .kg1, sku: " 42 ", lengthMeters: 139)
        XCTAssertEqual(custom.sku, "42")
        XCTAssertEqual(custom.lengthMeters, 139)
        XCTAssertNil(custom.spoolSize)
        
        let plain = RFIDTagData(profile: base, color: .blue, spoolSize: .kg1, sku: "  ", lengthMeters: nil)
        XCTAssertEqual(plain.sku, "PROFILE")
        XCTAssertEqual(plain.lengthMeters, 330)
    }
    
    func testGramConversion() {
        XCTAssertEqual(SpoolSize.length(forGrams: 1000), 330)
        XCTAssertEqual(SpoolSize.length(forGrams: 500), 165)
        XCTAssertEqual(SpoolSize.grams(forLength: 330), 1000)
    }
    
    // MARK: - Profiles
    
    func testFreshInstallPresets() {
        let database = FilamentDatabase(defaults: defaults)
        XCTAssertEqual(database.profiles.count, 30)
        XCTAssertTrue(database.profiles.contains { $0.type == .plaPlus && $0.sku == "AHPLPBK-102" })
    }
    
    func testProfilesPersist() {
        let database = FilamentDatabase(defaults: defaults)
        database.addProfile(profile("Mine", .tpu, "T-9"))
        XCTAssertTrue(FilamentDatabase(defaults: defaults).profiles.contains { $0.sku == "T-9" })
    }
    
    func testUpgradeKeepsProfilesAndAddsNewMaterialsOnce() throws {
        struct Saved: Codable {
            var id = UUID()
            var name: String
            var brand: String
            var type: String
            var sku: String
            var temperatures: TemperatureSettings
            var isCustom: Bool
        }
        let temps = TemperatureSettings(extruderMin: 205, extruderMax: 225, bedMin: 50, bedMax: 70)
        let saved = [Saved(name: "Anycubic PLA Plus", brand: "Anycubic", type: "PLA Plus", sku: "AHPLLB-103",
                           temperatures: temps, isCustom: true),
                     Saved(name: "Mine", brand: "Sunlu", type: "PETG", sku: "7", temperatures: temps, isCustom: true)]
        defaults.set(try JSONEncoder().encode(saved), forKey: "allFilamentProfiles")
        
        let upgraded = FilamentDatabase(defaults: defaults)
        XCTAssertEqual(upgraded.profiles[0].type, .plaPlus)
        XCTAssertEqual(upgraded.profiles[0].temperatures, temps)
        XCTAssertEqual(upgraded.profiles.count, 2 + 13)
        XCTAssertEqual(FilamentDatabase(defaults: defaults).profiles.count, 15)
    }
    
    func testTagResolvesToExistingProfile() {
        let database = FilamentDatabase(defaults: defaults)
        let count = database.profiles.count
        
        // A tag from an older version of this app: full brand name, own SKU
        let tag = RFIDTagData(sku: "SPOOL-7", brand: "Anycubic", material: "PLA+", color: .blue,
                              temperatures: .defaultTemperatures(for: .plaPlus), lengthMeters: 330)
        let match = tag.resolveProfile(in: database)
        XCTAssertEqual(match.profile.brand, "Anycubic")
        XCTAssertFalse(match.exactSKU)
        XCTAssertEqual(database.profiles.count, count, "A per-spool SKU must not create a profile")
        
        let unknown = RFIDTagData(sku: "", brand: "NewBrand", material: "PCTG", color: .blue,
                                  temperatures: .defaultTemperatures(for: FilamentType("PCTG")), lengthMeters: 330)
        let fresh = unknown.resolveProfile(in: database)
        XCTAssertFalse(fresh.isSaved, "A profile built from a tag is offered, not saved")
        XCTAssertEqual(fresh.profile.type.rawValue, "PCTG")
        XCTAssertEqual(database.profiles.count, count)
        XCTAssertTrue(match.isSaved)
    }
    
    func testNextSKU() {
        XCTAssertEqual(RFIDTagData.nextSKU(after: "42"), "43")
        XCTAssertEqual(RFIDTagData.nextSKU(after: "SPOOL-009"), "SPOOL-010")
        XCTAssertEqual(RFIDTagData.nextSKU(after: "A99"), "A100")
        XCTAssertNil(RFIDTagData.nextSKU(after: "AHPLPBK"))
        XCTAssertNil(RFIDTagData.nextSKU(after: ""))
    }
    
    func testTemperaturesAreNormalized() {
        let typed = TemperatureSettings(extruderMin: 260, extruderMax: 220, bedMin: -5, bedMax: 900).normalized()
        XCTAssertEqual(typed, TemperatureSettings(extruderMin: 220, extruderMax: 260, bedMin: 0, bedMax: 200))
    }
    
    func testHexColor() {
        XCTAssertEqual(Color(red: 1, green: 0, blue: 0).hexRGB, "#FF0000")
        XCTAssertEqual(Color.white.hexRGB, "#FFFFFF")
    }
    
    func testBackupRoundTripSkipsDuplicates() throws {
        let source = FilamentDatabase(defaults: defaults)
        source.addProfile(profile("Mine", .asa, "A-1"))
        let backup = source.exportData()
        
        XCTAssertEqual(try source.importProfiles(from: backup), 0)
        source.deleteProfile(source.profiles.last!)
        XCTAssertEqual(try source.importProfiles(from: backup), 1)
        XCTAssertThrowsError(try source.importProfiles(from: Data("nope".utf8)))
    }
    
    // MARK: - Spools
    
    private func temporaryFile() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("spools-\(UUID().uuidString).json")
    }
    
    func testInventoryKeepsOneRecordPerTag() {
        let url = temporaryFile()
        defer { try? FileManager.default.removeItem(at: url) }
        let inventory = SpoolInventory(fileURL: url)
        let first = RFIDTagData(sku: "S-1", brand: "AC", material: "PLA", color: Color(red: 1, green: 0, blue: 0),
                                temperatures: .defaultTemperatures(for: .pla), lengthMeters: 330)
        
        var record = inventory.record(first, uid: "04:AA", format: "ACE")
        XCTAssertEqual(record.remainingGrams, 1000)
        XCTAssertEqual(record.colorHex, "#FF0000")
        record.location = "Shelf 2"
        record.spoolmanID = "17"
        inventory.update(record)
        
        // Rewriting the same tag refreshes the data and keeps what the owner entered
        var second = first
        second.material = "PETG"
        second.lengthMeters = 165
        inventory.record(second, uid: "04:AA", format: "ACE")
        XCTAssertEqual(inventory.spools.count, 1)
        XCTAssertEqual(inventory.spools[0].material, "PETG")
        XCTAssertEqual(inventory.spools[0].remainingGrams, 500)
        XCTAssertEqual(inventory.spools[0].location, "Shelf 2")
        XCTAssertEqual(inventory.spools[0].spoolmanID, "17")
        
        inventory.record(first, uid: "04:BB", format: "ACE")
        XCTAssertEqual(SpoolInventory(fileURL: url).spools.count, 2, "Spools persist")
        
        inventory.delete(inventory.spools[0])
        XCTAssertEqual(inventory.spools.count, 1)
    }
    
    func testSpoolRecordRoundTripsTagData() {
        let data = RFIDTagData(sku: "S-9", brand: "Sunlu", material: "PLA+", color: Color(red: 0, green: 0.5, blue: 1),
                               temperatures: .defaultTemperatures(for: .plaPlus), lengthMeters: 198)
        let record = SpoolRecord(data: data, uid: "", format: "ACE")
        XCTAssertEqual(record.tagData.toBytes(), data.toBytes())
    }
    
    func testLabelQRPayload() {
        let data = RFIDTagData(sku: "S-9", brand: "AC", material: "PLA", color: .blue,
                               temperatures: .defaultTemperatures(for: .pla), lengthMeters: 330)
        var record = SpoolRecord(data: data, uid: "", format: "ACE")
        XCTAssertEqual(record.qrPayload, "S-9")
        record.spoolmanID = "42"
        XCTAssertEqual(record.qrPayload, "web+spoolman:s-42")
        record.spoolmanID = "abc"
        XCTAssertEqual(record.qrPayload, "S-9")
        record.sku = ""
        XCTAssertEqual(record.qrPayload, "Anycubic PLA")
        XCTAssertNotNil(QRCode.image(for: record.qrPayload))
    }
    
    // MARK: - NDEF
    
    func testNDEFShortRecordLayout() {
        let record = NDEFRecord.mime("a/b", payload: Array("hi".utf8))
        // MB|ME|SR|TNF=media, type length 3, payload length 2, type, payload
        XCTAssertEqual(NDEF.encode([record]), [0xD2, 0x03, 0x02, 0x61, 0x2F, 0x62, 0x68, 0x69])
        XCTAssertEqual(try NDEF.decode(NDEF.encode([record])), [record])
    }
    
    func testNDEFLongRecordAndTLV() throws {
        let payload = [UInt8](repeating: 0x41, count: 300)
        let record = NDEFRecord.mime("application/json", payload: payload)
        let memory = NDEF.tagMemory(for: [record])
        XCTAssertEqual(memory[0], 0x03)
        XCTAssertEqual(memory[1], 0xFF, "Messages of 255 bytes or more use the 3-byte length form")
        XCTAssertEqual(memory.count % 4, 0)
        XCTAssertTrue(memory.contains(0xFE))
        let decoded = try NDEF.records(inTagMemory: memory + [0, 0, 0, 0])
        XCTAssertEqual(decoded, [record])
        XCTAssertEqual(decoded.first?.mimeType, "application/json")
    }
    
    func testNDEFSkipsOtherTLVs() throws {
        let record = NDEFRecord.mime("x/y", payload: [1, 2, 3])
        // NULL TLV, then a lock control TLV, then the message
        let memory: [UInt8] = [0x00, 0x01, 0x03, 0xA0, 0x0C, 0x34] + NDEF.tagMemory(for: [record])
        XCTAssertEqual(try NDEF.records(inTagMemory: memory), [record])
    }
    
    func testNDEFRejectsNonNDEFMemory() {
        let ace = RFIDTagData(profile: profile("Anycubic", .pla, ""), color: .blue, spoolSize: .kg1).toBytes()
        XCTAssertThrowsError(try NDEF.records(inTagMemory: ace))
        XCTAssertThrowsError(try NDEF.records(inTagMemory: [0xFE, 0, 0, 0]))
    }
    
    func testACETypeFieldIsSixteenBytes() {
        let data = RFIDTagData(sku: "", brand: "AC", material: "PLA Silk Dual-Tricolor Extra", color: .red,
                               temperatures: .defaultTemperatures(for: .pla), lengthMeters: 330)
        let bytes = data.toBytes()
        XCTAssertEqual(String(decoding: bytes[44..<60], as: UTF8.self), "PLA Silk Dual-Tr")
        XCTAssertEqual(Array(bytes[60..<64]), [0, 0, 0, 0], "Page 19 stays empty, as on genuine tags")
        XCTAssertTrue(FilamentType.plaPlus.isAnycubicType)
        XCTAssertFalse(FilamentType.nylon.isAnycubicType)
    }
    
    // MARK: - Format detection
    
    func testACEIsDetected() {
        let data = RFIDTagData(profile: profile("Anycubic", .pla, "X"), color: .blue, spoolSize: .kg1)
        let written = try? TagCodec.encode(data, as: .ace)
        XCTAssertEqual(written?.count, 112, "ACE writes pages 4 through 31")
        XCTAssertEqual(TagCodec.decode(data.toBytes())?.format, .ace)
        XCTAssertNil(TagCodec.decode([UInt8](repeating: 0, count: 144)))
        XCTAssertNil(TagCodec.bytesToRead(startingWith: data.toBytes()), "ACE memory is not NDEF")
    }
    
    func testNDEFReadLength() {
        let record = NDEFRecord.mime("application/json", payload: [UInt8](repeating: 0x20, count: 400))
        let memory = NDEF.tagMemory(for: [record])
        let needed = TagCodec.bytesToRead(startingWith: Array(memory.prefix(144)))
        XCTAssertEqual(needed, memory.firstIndex(of: 0xFE).map { $0 + 1 })
        XCTAssertGreaterThan(needed ?? 0, 144)
    }
    
    // MARK: - Other formats
    
    private func bytes(_ hex: String) -> [UInt8] {
        hex.split(separator: " ").map { UInt8($0, radix: 16)! }
    }
    
    private func sample(_ material: String, brand: String = "Sunlu", sku: String = "") -> RFIDTagData {
        RFIDTagData(sku: sku, brand: brand, material: material, color: Color(red: 1, green: 0x37 / 255.0, blue: 0),
                    temperatures: TemperatureSettings(extruderMin: 210, extruderMax: 240, bedMin: 50, bedMax: 60),
                    lengthMeters: 330)
    }
    
    /// The README example record, framed as the OpenSpool firmware writes it
    func testOpenSpoolReadsReadmeExample() throws {
        let json = #"{"protocol":"openspool","version":"1.0","type":"PLA","color_hex":"FFAABB","brand":"Generic","min_temp":"220","max_temp":"240"}"#
        let memory = [0x03, 0x91, 0xD2, 0x10, 0x7E] + Array("application/json".utf8) + Array(json.utf8) + [0xFE]
        XCTAssertEqual(memory.count, 148)
        let decoded = try XCTUnwrap(TagCodec.decode(memory))
        XCTAssertEqual(decoded.format, .openSpool)
        XCTAssertEqual(decoded.data.material, "PLA")
        XCTAssertEqual(decoded.data.brand, "Generic")
        XCTAssertEqual(decoded.data.color.hexRGB, "#FFAABB")
        XCTAssertEqual(decoded.data.temperatures.extruderMin, 220)
        XCTAssertEqual(decoded.data.temperatures.extruderMax, 240)
    }
    
    func testOpenSpoolWritesReadmeLayout() throws {
        let memory = try TagCodec.encode(sample("PLA", brand: "AC"), as: .openSpool)
        XCTAssertEqual(Array(memory.prefix(1)), [0x03])
        XCTAssertLessThan(memory[1], 0xFF, "The firmware only reads the one-byte TLV length")
        let record = try XCTUnwrap(NDEF.records(inTagMemory: memory).first)
        XCTAssertEqual(record.mimeType, "application/json")
        XCTAssertEqual(String(decoding: record.payload, as: UTF8.self),
                       #"{"protocol":"openspool","version":"1.0","type":"PLA","color_hex":"FF3700","brand":"Anycubic","min_temp":"210","max_temp":"240"}"#)
        XCTAssertEqual(TagCodec.decode(memory)?.format, .openSpool)
    }
    
    /// The constructed example in the spec notes, built from spec.json values
    func testOpenTag3DLayout() throws {
        var data = sample("PLA", brand: "Example Brand")
        data.color = Color(red: 1, green: 166 / 255.0, blue: 77 / 255.0)
        data.temperatures = TemperatureSettings(extruderMin: 210, extruderMax: 210, bedMin: 60, bedMax: 60)
        let memory = try TagCodec.encode(data, as: .openTag3D)
        XCTAssertEqual(Array(memory.prefix(5)), [0x03, 0xF8, 0xD2, 0x15, 0xE0])
        let p = try XCTUnwrap(NDEF.records(inTagMemory: memory).first?.payload)
        XCTAssertEqual(p.count, 224)
        XCTAssertEqual(Array(p[0x00..<0x02]), [0x07, 0xD4])
        XCTAssertEqual(Array(p[0x02..<0x07]), bytes("50 4C 41 00 00"))
        XCTAssertEqual(Array(p[0x0C..<0x1C]), bytes("45 78 61 6D 70 6C 65 20 42 72 61 6E 64 00 00 00"))
        XCTAssertEqual(Array(p[0x3C..<0x40]), bytes("FF A6 4D FF"))
        XCTAssertEqual(Array(p[0x8C..<0x8E]), bytes("06 D6"))
        XCTAssertEqual(p[0x90], 0x2A)
        XCTAssertEqual(p[0x93], 0x00)
        XCTAssertEqual(p[0x94], 0x0C)
        XCTAssertEqual(Array(p[0x9C..<0xA0]), bytes("04 D8 03 E8"))
    }
    
    func testOpenTag3DRoundTrip() throws {
        for material in ["PLA+", "PLA Silk", "PETG-CF", "PLA High Speed", "PLA Galaxy", "TPU"] {
            let data = sample(material, sku: "S-12")
            let decoded = try XCTUnwrap(TagCodec.decode(TagCodec.encode(data, as: .openTag3D)))
            XCTAssertEqual(decoded.format, .openTag3D)
            XCTAssertEqual(decoded.data.material, material)
            XCTAssertEqual(decoded.data.brand, "Sunlu")
            XCTAssertEqual(decoded.data.sku, "S-12")
            XCTAssertEqual(decoded.data.temperatures, data.temperatures)
            XCTAssertEqual(decoded.data.lengthMeters, 330)
        }
    }
    
    func testOpenTag3DRejectsNewerMajorVersion() {
        var p = [UInt8](repeating: 0, count: 224)
        p[0] = 0x0B; p[1] = 0xB8   // 3000
        XCTAssertNil(OpenTag3DCodec.decode([NDEFRecord.mime("application/opentag3d", payload: p)]))
    }
    
    /// README section 4 field values at the normative offsets
    func testTigerTagReadsReadmeExample() throws {
        var b = [UInt8](repeating: 0, count: 144)
        b.replaceSubrange(0..<24, with: bytes("5B F5 92 64 FF FF FF FF 95 4B 68 00 8E 38 4D F9 FF 00 00 FF 00 03 E8 15"))
        b.replaceSubrange(24..<36, with: bytes("00 C3 00 E6 32 05 32 3C 2F 7A 0A 5C"))
        b.replaceSubrange(44..<46, with: bytes("00 E6"))
        b.replaceSubrange(48..<59, with: Array("Starter Red".utf8))
        b.replaceSubrange(76..<79, with: bytes("00 03 E8"))
        let decoded = try XCTUnwrap(TagCodec.decode(b))
        XCTAssertEqual(decoded.format, .tigerTag)
        XCTAssertEqual(decoded.data.material, "PLA")
        XCTAssertEqual(decoded.data.brand, "Rosa3D")
        XCTAssertEqual(decoded.data.color.hexRGB, "#FF0000")
        XCTAssertEqual(decoded.data.temperatures, TemperatureSettings(extruderMin: 195, extruderMax: 230, bedMin: 50, bedMax: 60))
        XCTAssertEqual(decoded.data.lengthMeters, 330)
    }
    
    func testTigerTagWritesUnsignedStandardTag() throws {
        let b = try TigerTagCodec.encode(sample("PLA Matte", brand: "AC", sku: "S-7"), now: Date(timeIntervalSince1970: 946_684_800 + 100))
        XCTAssertEqual(b.count, 144)
        XCTAssertEqual(Array(b[0..<8]), bytes("5B F5 92 64 FF FF FF FF"))
        XCTAssertEqual(Array(b[8..<10]), bytes("95 4B"), "PLA")
        XCTAssertEqual(b[10], 247, "Matt aspect")
        XCTAssertEqual(Array(b[12..<14]), bytes("8E 38"), "filament, 1.75 mm")
        XCTAssertEqual(FormatHelpers.readUInt(b, 14, 2), 15962, "Anycubic")
        XCTAssertEqual(Array(b[20..<24]), bytes("00 03 E8 15"), "1000 g")
        XCTAssertEqual(FormatHelpers.readUInt(b, 32, 4), 100)
        XCTAssertTrue(b[80..<144].allSatisfy { $0 == 0 }, "Signature area empty")
        let decoded = try XCTUnwrap(TagCodec.decode(b))
        XCTAssertEqual(decoded.data.material, "PLA Matte")
        XCTAssertEqual(decoded.data.brand, "Anycubic")
        XCTAssertEqual(decoded.data.sku, "S-7")
        XCTAssertThrowsError(try TigerTagCodec.encode(sample("Unobtainium")))
    }
    
    /// The README's PLA-CF example, pages 16 to 24
    func testElegooMatchesReadmeExample() throws {
        let b = try TagCodec.encode(sample("PLA-CF"), as: .elegoo)
        XCTAssertEqual(b.count, 84)
        XCTAssertTrue(b[0..<48].allSatisfy { $0 == 0 })
        XCTAssertEqual(Array(b[48..<84]), bytes("36 EE EE EE EE 00 00 00 00 80 76 65 00 04 00 00 FF 37 00 FF 00 D2 00 F0 00 00 00 00 00 AF 03 E8 00 36 C8 00"))
    }
    
    /// Pages 4 to 24 of the real Elegoo spool dump
    func testElegooReadsRealSpool() throws {
        let dump = bytes("01 03 A0 0C 34 03 0F D1 01 0B 55 02 65 6C 65 67 6F 6F 2E 63 6F 6D FE 00") +
            [UInt8](repeating: 0, count: 24) +
            bytes("36 EE EE EE EE 00 00 00 00 80 76 65 00 00 00 00 00 00 00 FF 00 BE 00 E6 00 00 00 00 00 AF 03 E8 00 36 C8 00")
        let decoded = try XCTUnwrap(TagCodec.decode(dump))
        XCTAssertEqual(decoded.format, .elegoo, "The factory URI record must not hide the Elegoo data")
        XCTAssertEqual(decoded.data.material, "PLA")
        XCTAssertEqual(decoded.data.color.hexRGB, "#000000")
        XCTAssertEqual(decoded.data.temperatures.extruderMin, 190)
        XCTAssertEqual(decoded.data.temperatures.extruderMax, 230)
        XCTAssertEqual(decoded.data.lengthMeters, 330)
        XCTAssertEqual(ElegooCodec.decodeMaterial(ArraySlice(bytes("80 69 84 71"))), "PETG")
    }
    
    func testEveryFormatRoundTripsCommonMaterials() throws {
        for format in TagFormat.allCases {
            for material in ["PLA", "PETG", "ABS", "TPU"] {
                let memory = try TagCodec.encode(sample(material), as: format)
                let decoded = try XCTUnwrap(TagCodec.decode(memory), "\(format) \(material)")
                XCTAssertEqual(decoded.format, format)
                XCTAssertEqual(FilamentType(decoded.data.material).rawValue.hasPrefix(material), true, "\(format) \(material)")
                XCTAssertEqual(decoded.data.color.hexRGB, "#FF3700", "\(format)")
            }
        }
    }
    
    // MARK: - Filament library
    
    /// A trimmed copy of the real Anycubic brand file from the database
    func testLibraryDecodesBrandFile() throws {
        let json = """
        {"version":"1","brand":{"uuid":"u","id":"b","name":"Anycubic","slug":"anycubic"},
         "materials":[{"id":"m","material":"PLA"}],
         "filaments":[{"id":"f1","name":"PLA Plus","material":"PLA","min_print_temperature":205,"max_print_temperature":225,
                       "min_bed_temperature":50,"max_bed_temperature":60,"density":1.24},
                      {"id":"f2","name":"High-Speed PLA","material":"PLA"},
                      {"id":"f3","name":"Translucent PETG","material":"PETG"}],
         "variants":[{"id":"v1","name":"Black","color_hex":"#212721","filament_id":"f1","slug":"black","discontinued":false},
                     {"id":"v2","name":"Dual","color_hex":["#F4AC23","#2E56F1"],"filament_id":"f1"}],
         "sizes":[{"id":"s1","variant_id":"v1","filament_weight":1000,"diameter":1.75}],
         "purchase_links":[]}
        """
        let brand = try JSONDecoder().decode(OFDB.Brand.self, from: Data(json.utf8))
        XCTAssertEqual(brand.brand.name, "Anycubic")
        XCTAssertEqual(brand.variants[0].hex, "#212721")
        XCTAssertEqual(brand.variants[1].hex, "#F4AC23", "Multi-colour variants use the first colour")
        XCTAssertEqual(brand.sizes[0].filament_weight, 1000)
        XCTAssertEqual(OFDB.materialType(for: brand.filaments[0]), .plaPlus)
        XCTAssertEqual(OFDB.materialType(for: brand.filaments[1]), .plaHighSpeed)
        XCTAssertEqual(OFDB.materialType(for: brand.filaments[2]), .petg)
        XCTAssertEqual(OFDB.brandURL(slug: "bambu_lab")?.absoluteString,
                       "https://api.openfilamentdatabase.org/json/brands/bambu_lab.json")
    }
    
    func testProductLineShowsInName() {
        var profile = profile("Sunlu", .pla, "")
        XCTAssertEqual(profile.displayName, "Sunlu PLA")
        profile.productLine = "PLA Meta"
        XCTAssertEqual(profile.displayName, "Sunlu PLA Meta")
    }
    
    // MARK: - Tag types
    
    func testTagTypeFromVersionResponse() {
        func version(_ size: UInt8) -> Data { Data([0x00, 0x04, 0x04, 0x02, 0x01, 0x00, size, 0x03]) }
        XCTAssertEqual(NTAGType(versionResponse: version(0x0F)), .ntag213)
        XCTAssertEqual(NTAGType(versionResponse: version(0x11)), .ntag215)
        XCTAssertEqual(NTAGType(versionResponse: version(0x13)), .ntag216)
        XCTAssertEqual(NTAGType(versionResponse: Data([0x00])), .unknown)
    }
    
    func testConfigPagesPerTagType() {
        XCTAssertEqual(NTAGType.ntag213.configPage, 41)
        XCTAssertEqual(NTAGType.ntag215.configPage, 131)
        XCTAssertEqual(NTAGType.ntag216.configPage, 227)
        XCTAssertNil(NTAGType.unknown.configPage)
        XCTAssertEqual(NTAGType.ntag215.dynamicLockPage, 130)
        XCTAssertEqual(NTAGType.ntag215.label(forPage: 133), "PWD")
        XCTAssertEqual(NTAGType.ntag213.label(forPage: 20), "Color")
    }
}
