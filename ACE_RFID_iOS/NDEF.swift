//
//  NDEF.swift
//  Spool Programmer
//
//  NDEF messages on NFC Forum Type 2 tags (NTAG21x), encoded by hand so the
//  same page-write path as the ACE format can be used.
//

import Foundation

/// One NDEF record. Only what filament tags use: well-known, MIME and empty.
struct NDEFRecord: Equatable {
    enum TypeNameFormat: UInt8 {
        case empty = 0x00
        case wellKnown = 0x01
        case media = 0x02
        case absoluteURI = 0x03
        case external = 0x04
        case unknown = 0x05
        case unchanged = 0x06
    }
    
    var tnf: TypeNameFormat
    var type: [UInt8]
    var id: [UInt8] = []
    var payload: [UInt8]
    
    static func mime(_ type: String, payload: [UInt8]) -> NDEFRecord {
        NDEFRecord(tnf: .media, type: Array(type.utf8), payload: payload)
    }
    
    var mimeType: String? {
        tnf == .media ? String(decoding: type, as: UTF8.self) : nil
    }
}

enum NDEF {
    enum DecodeError: Error, Equatable {
        case noMessage
        case truncated
        case chunked
    }
    
    // MARK: Messages
    
    static func encode(_ records: [NDEFRecord]) -> [UInt8] {
        var bytes = [UInt8]()
        for (index, record) in records.enumerated() {
            let short = record.payload.count <= 255
            var header = record.tnf.rawValue
            if index == 0 { header |= 0x80 }                  // MB
            if index == records.count - 1 { header |= 0x40 }  // ME
            if short { header |= 0x10 }                        // SR
            if !record.id.isEmpty { header |= 0x08 }           // IL
            bytes.append(header)
            bytes.append(UInt8(record.type.count))
            if short {
                bytes.append(UInt8(record.payload.count))
            } else {
                let length = UInt32(record.payload.count)
                bytes += [UInt8(length >> 24), UInt8((length >> 16) & 0xFF),
                          UInt8((length >> 8) & 0xFF), UInt8(length & 0xFF)]
            }
            if !record.id.isEmpty { bytes.append(UInt8(record.id.count)) }
            bytes += record.type
            bytes += record.id
            bytes += record.payload
        }
        return bytes
    }
    
    static func decode(_ message: [UInt8]) throws -> [NDEFRecord] {
        var records = [NDEFRecord]()
        var i = 0
        while i < message.count {
            let header = message[i]
            let short = header & 0x10 != 0
            let hasID = header & 0x08 != 0
            if header & 0x20 != 0 { throw DecodeError.chunked }
            guard let tnf = NDEFRecord.TypeNameFormat(rawValue: header & 0x07) else { throw DecodeError.truncated }
            i += 1
            
            func take(_ n: Int) throws -> [UInt8] {
                guard n >= 0, i + n <= message.count else { throw DecodeError.truncated }
                defer { i += n }
                return Array(message[i..<i + n])
            }
            
            let typeLength = Int(try take(1)[0])
            let payloadLength: Int
            if short {
                payloadLength = Int(try take(1)[0])
            } else {
                let b = try take(4)
                payloadLength = Int(b[0]) << 24 | Int(b[1]) << 16 | Int(b[2]) << 8 | Int(b[3])
            }
            let idLength = hasID ? Int(try take(1)[0]) : 0
            let type = try take(typeLength)
            let id = try take(idLength)
            let payload = try take(payloadLength)
            records.append(NDEFRecord(tnf: tnf, type: type, id: id, payload: payload))
            if header & 0x40 != 0 { break }  // ME
        }
        return records
    }
    
    // MARK: Type 2 tag memory
    
    /// The bytes to write from page 4: the NDEF message TLV, then a
    /// terminator TLV, zero-padded to a whole page.
    static func tagMemory(for records: [NDEFRecord]) -> [UInt8] {
        let message = encode(records)
        var bytes: [UInt8] = [0x03]
        if message.count < 0xFF {
            bytes.append(UInt8(message.count))
        } else {
            bytes += [0xFF, UInt8(message.count >> 8), UInt8(message.count & 0xFF)]
        }
        bytes += message
        bytes.append(0xFE)
        while bytes.count % 4 != 0 { bytes.append(0x00) }
        return bytes
    }
    
    /// Finds the NDEF message TLV in tag memory read from page 4
    static func message(inTagMemory memory: [UInt8]) throws -> [UInt8] {
        var i = 0
        while i < memory.count {
            let tag = memory[i]
            switch tag {
            case 0x00:  // NULL TLV
                i += 1
                continue
            case 0xFE:  // terminator
                throw DecodeError.noMessage
            case 0x01, 0x02, 0x03, 0xFD:  // lock control, memory control, NDEF, proprietary
                break
            default:
                // Not a Type 2 TLV, so this memory is not NDEF (an ACE tag, say)
                throw DecodeError.noMessage
            }
            guard i + 1 < memory.count else { throw DecodeError.truncated }
            var length = Int(memory[i + 1])
            var start = i + 2
            if length == 0xFF {
                guard i + 3 < memory.count else { throw DecodeError.truncated }
                length = Int(memory[i + 2]) << 8 | Int(memory[i + 3])
                start = i + 4
            }
            guard start + length <= memory.count else { throw DecodeError.truncated }
            if tag == 0x03 {
                return Array(memory[start..<start + length])
            }
            i = start + length  // lock control, memory control, proprietary
        }
        throw DecodeError.noMessage
    }
    
    static func records(inTagMemory memory: [UInt8]) throws -> [NDEFRecord] {
        try decode(message(inTagMemory: memory))
    }
}
