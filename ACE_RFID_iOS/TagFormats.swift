//
//  TagFormats.swift
//  Spool Programmer
//
//  The tag formats this app can write, and how to tell them apart on read
//

import Foundation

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
        case .unsupported(let format): return "\(format.displayName) is not supported yet"
        case .tooLarge(let needed, let available): return "Tag too small: needs \(needed) bytes, has \(available)"
        case .invalid(let reason): return reason
        }
    }
}

enum TagCodec {
    /// Bytes this app writes for the ACE format: pages 4 through 31
    static let aceWrittenBytes = 112
    
    static func canEncode(_ format: TagFormat) -> Bool {
        switch format {
        case .ace: return true
        default: return false
        }
    }
    
    /// Tag memory to write from page 4, padded to whole pages
    static func encode(_ data: RFIDTagData, as format: TagFormat) throws -> [UInt8] {
        switch format {
        case .ace:
            return Array(data.toBytes().prefix(aceWrittenBytes))
        default:
            throw TagCodecError.unsupported(format)
        }
    }
    
    /// Works out which format tag memory (read from page 4) is in
    static func decode(_ memory: [UInt8]) -> (format: TagFormat, data: RFIDTagData)? {
        if memory.count >= 4, memory[0] == 0x7B, memory[1] == 0x00, memory[2] == 0x65, memory[3] == 0x00,
           let data = RFIDTagData.fromBytes(memory) {
            return (.ace, data)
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
