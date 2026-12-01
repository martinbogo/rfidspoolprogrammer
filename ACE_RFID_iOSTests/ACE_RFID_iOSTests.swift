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
