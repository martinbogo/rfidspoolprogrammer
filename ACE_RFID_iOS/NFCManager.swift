//
//  NFCManager.swift
//  ACE RFID iOS
//
//  NFC Tag Reading and Writing Manager
//
//  Note: Sendable warnings from CoreNFC are expected and safe to ignore.
//  Apple's CoreNFC framework doesn't conform to Sendable protocol yet,
//  but NFC operations are internally synchronized and thread-safe.
//

import Foundation
@preconcurrency import CoreNFC
import Combine
import UIKit

// MARK: - Debug Helper
private func debugLog(_ message: String) {
    #if DEBUG
    print(message)
    #endif
}

// MARK: - Tag Types

/// The NTAG21x variants this app writes. They differ in size, which moves
/// the lock and password pages, so those must never be assumed.
enum NTAGType: Equatable {
    case ntag213
    case ntag215
    case ntag216
    case unknown
    
    /// Reads the storage size byte of a GET_VERSION response
    init(versionResponse: Data) {
        guard versionResponse.count >= 7 else {
            self = .unknown
            return
        }
        switch versionResponse[versionResponse.startIndex + 6] {
        case 0x0F: self = .ntag213
        case 0x11: self = .ntag215
        case 0x13: self = .ntag216
        default: self = .unknown
        }
    }
    
    var displayName: String {
        switch self {
        case .ntag213: return "NTAG213"
        case .ntag215: return "NTAG215"
        case .ntag216: return "NTAG216"
        case .unknown: return "NTAG213/215/216"
        }
    }
    
    /// User memory in bytes
    var userBytes: Int {
        switch self {
        case .ntag213, .unknown: return 144
        case .ntag215: return 504
        case .ntag216: return 888
        }
    }
    
    /// Total pages, including configuration. Unknown tags are read up to the
    /// end of the smallest variant's user memory.
    var totalPages: Int {
        switch self {
        case .ntag213: return 45
        case .ntag215: return 135
        case .ntag216: return 231
        case .unknown: return 40
        }
    }
    
    /// What a page holds, for the memory dump
    func label(forPage page: Int) -> String {
        switch page {
        case 0, 1: return "UID"
        case 2: return "Lock"
        case 3: return "CC"
        case 4: return "Header"
        case 5...9: return "SKU"
        case 10...14: return "Brand"
        case 15...19: return "Type"
        case 20: return "Color"
        case 24: return "Extruder"
        case 29: return "Bed"
        case 30: return "Size"
        default: break
        }
        if let lock = dynamicLockPage, page == Int(lock) { return "Dyn lock" }
        if let config = configPage {
            switch page - Int(config) {
            case 0: return "Config"
            case 1: return "Access"
            case 2: return "PWD"
            case 3: return "PACK"
            default: break
            }
        }
        return ""
    }
    
    /// Page holding the dynamic lock bytes
    var dynamicLockPage: UInt8? {
        switch self {
        case .ntag213: return 40
        case .ntag215: return 130
        case .ntag216: return 226
        case .unknown: return nil
        }
    }
    
    /// First configuration page. AUTH0 is its byte 3; ACCESS, PWD and PACK follow.
    var configPage: UInt8? {
        switch self {
        case .ntag213: return 41
        case .ntag215: return 131
        case .ntag216: return 227
        case .unknown: return nil
        }
    }
    
    /// Size byte of the capability container. Unknown tags get the smallest
    /// value because these bits cannot be cleared once written.
    var capabilityContainerSize: UInt8 {
        switch self {
        case .ntag213, .unknown: return 0x12
        case .ntag215: return 0x3E
        case .ntag216: return 0x6D
        }
    }
}

enum StatusLevel {
    case info
    case success
    case error
}

/// Result of inspecting a tag's lock and password configuration
struct TagLockReport {
    var text: String
    var passwordProtected = false
    var pagesLocked = false
}

class NFCManager: NSObject, ObservableObject {
    @Published var isScanning = false
    @Published var tagUID: String = ""
    @Published var tagType: String = ""
    @Published var statusMessage: String = ""
    @Published var statusLevel: StatusLevel = .info
    /// Goes up by one after every successful write
    @Published var writeCount = 0
    /// What the most recent successful write put on the tag
    private(set) var lastWrittenData: RFIDTagData?
    @Published var lastReadData: RFIDTagData?
    @Published var lastReadBytes: [UInt8]?
    @Published var tagLockStatus: String = ""
    
    /// User memory of the last identified tag, in bytes
    @Published var tagUserBytes: Int = NTAGType.unknown.userBytes
    
    private var nfcSession: NFCTagReaderSession?
    
    // Retry bookkeeping. A session iOS drops is reopened once; a tag that
    // loses its connection is polled for again within the same session.
    private var sessionRetryCount = 0
    private var tagRetryCount = 0
    private var operationFinished = true
    private var passwordTried = false
    
    /// Factory default passwords, tried in this order as the Android app does
    private static let defaultPasswords: [[UInt8]] = [
        [0xFF, 0xFF, 0xFF, 0xFF],
        [0x00, 0x00, 0x00, 0x00]
    ]
    private static let maxSessionRetries = 1
    private static let maxTagRetries = 2
    private static let sessionRetryDelay: TimeInterval = 1.0
    
    /// Largest NTAG user memory, the most a read will ever fetch
    private static let maxUserBytes = 888
    private var currentOperation: NFCOperation = .none
    private var writeData: RFIDTagData?
    private var writeFormat: TagFormat = .ace
    /// Format of the last tag read
    @Published var lastReadFormat: TagFormat?
    
    // Haptic feedback generators
    private let successFeedback = UINotificationFeedbackGenerator()
    private let errorFeedback = UINotificationFeedbackGenerator()
    private let impactFeedback = UIImpactFeedbackGenerator(style: .medium)
    
    enum NFCOperation {
        case none
        case read
        case write(RFIDTagData)
        case format
        case checkLock
    }
    
    /// Sets the message shown on the main screen. Call on the main queue.
    func setStatus(_ message: String, _ level: StatusLevel = .info) {
        statusMessage = message
        statusLevel = level
    }
    
    // MARK: - Haptic Feedback
    
    private func playSuccessHaptic() {
        guard AppSettings.shared.hapticFeedbackEnabled else { return }
        DispatchQueue.main.async {
            self.successFeedback.notificationOccurred(.success)
        }
    }
    
    private func playErrorHaptic() {
        guard AppSettings.shared.hapticFeedbackEnabled else { return }
        DispatchQueue.main.async {
            self.errorFeedback.notificationOccurred(.error)
        }
    }
    
    private func playDetectionHaptic() {
        guard AppSettings.shared.hapticFeedbackEnabled else { return }
        DispatchQueue.main.async {
            self.impactFeedback.impactOccurred()
        }
    }
    
    // MARK: - Public Methods
    
    func startReadSession() {
        start(.read)
    }
    
    func startWriteSession(data: RFIDTagData, format: TagFormat = .ace) {
        writeData = data
        writeFormat = format
        start(.write(data))
    }
    
    func startFormatSession() {
        start(.format)
    }
    
    func checkTagLockStatus() {
        start(.checkLock)
    }
    
    func stopSession() {
        operationFinished = true
        nfcSession?.invalidate()
        isScanning = false
    }
    
    private func start(_ operation: NFCOperation) {
        guard NFCTagReaderSession.readingAvailable else {
            setStatus(String(localized: "NFC unavailable"), .error)
            return
        }
        
        currentOperation = operation
        sessionRetryCount = 0
        beginSession()
    }
    
    /// Opens a session for `currentOperation`. Also used to reopen one that iOS dropped.
    private func beginSession() {
        operationFinished = false
        tagRetryCount = 0
        passwordTried = false
        nfcSession = NFCTagReaderSession(pollingOption: [.iso14443, .iso15693], delegate: self)
        nfcSession?.alertMessage = sessionPrompt
        nfcSession?.begin()
        isScanning = true
    }
    
    private var sessionPrompt: String {
        switch currentOperation {
        case .read, .checkLock, .none:
            return String(localized: "Hold near tag")
        case .write:
            return String(localized: "Hold near tag. Keep steady.")
        case .format:
            return String(localized: "Hold near tag to erase")
        }
    }
    
    /// Closes the session and marks the operation as settled, so a late
    /// invalidation callback does not trigger an automatic retry.
    private func endSession(_ session: NFCTagReaderSession, alert: String? = nil, error: String? = nil) {
        operationFinished = true
        if let error = error {
            session.invalidate(errorMessage: error)
        } else {
            if let alert = alert {
                session.alertMessage = alert
            }
            session.invalidate()
        }
    }
    
    /// Asks the session to find the tag again after a dropped connection.
    /// Returns false once the retry budget for this session is spent.
    private func retryTag(_ session: NFCTagReaderSession) -> Bool {
        guard tagRetryCount < Self.maxTagRetries else { return false }
        tagRetryCount += 1
        debugLog("Tag connection lost, restarting polling (attempt \(tagRetryCount))")
        session.alertMessage = String(localized: "Retrying. Hold steady.")
        session.restartPolling()
        return true
    }

    // MARK: - Helper Methods
    
    /// Identifies the tag with GET_VERSION. Only call this when a failure is
    /// acceptable: a tag that does not know the command drops its connection,
    /// so this reconnects before handing back `.unknown`.
    private func identifyTag(_ tag: NFCMiFareTag, session: NFCTagReaderSession, completion: @escaping (NTAGType) -> Void) {
        tag.sendMiFareCommand(commandPacket: Data([0x60])) { response, error in
            if error == nil {
                let type = NTAGType(versionResponse: response)
                debugLog("Tag identified as \(type.displayName)")
                completion(type)
                return
            }
            debugLog("GET_VERSION failed, reconnecting: \(error?.localizedDescription ?? "")")
            session.connect(to: .miFare(tag)) { _ in
                completion(.unknown)
            }
        }
    }
    
    private func checkLockBytes(tag: NFCMiFareTag, type: NTAGType, completion: @escaping (TagLockReport) -> Void) {
        var report = TagLockReport(text: String(localized: "Tag type: \(type.displayName)") + "\n\n")
        
        // Page 2 holds the static lock bytes in bytes 2 and 3
        tag.sendMiFareCommand(commandPacket: Data([0x30, 0x02])) { response, error in
            if let error = error {
                report.text += String(localized: "Lock bytes unreadable")
                completion(report)
                return
            }
            guard response.count >= 4 else {
                report.text += String(localized: "Lock bytes unreadable")
                completion(report)
                return
            }
            
            let lock0 = response[2]
            let lock1 = response[3]
            report.text += String(format: "Static lock: %02X %02X\n", lock0, lock1)
            
            // lock0 bits 4-7 lock pages 4-7, lock1 locks pages 8-15
            if (lock0 & 0xF0) != 0 || lock1 != 0 {
                report.pagesLocked = true
                report.text += String(localized: "Pages 4-15: locked\n")
            } else {
                report.text += String(localized: "Pages 4-15: writable\n")
            }
            if lock0 & 0x08 != 0 {
                report.text += String(localized: "CC: locked\n")
            }
            if lock0 & 0x07 != 0 {
                report.text += String(localized: "Lock bits: frozen\n")
            }
            
            guard let dynamicLockPage = type.dynamicLockPage, let configPage = type.configPage else {
                report.text += String(localized: "\nUnknown tag type.\nDynamic locks and password not checked.")
                completion(report)
                return
            }
            
            tag.sendMiFareCommand(commandPacket: Data([0x30, dynamicLockPage])) { dynResponse, dynError in
                if let dynError = dynError {
                    report.text += String(localized: "\nDynamic lock unreadable")
                    completion(report)
                    return
                }
                guard dynResponse.count >= 3 else {
                    report.text += String(localized: "\nDynamic lock unreadable")
                    completion(report)
                    return
                }
                
                report.text += String(format: "\nDynamic lock: %02X %02X %02X\n",
                                      dynResponse[0], dynResponse[1], dynResponse[2])
                if dynResponse[0] != 0 || dynResponse[1] != 0 {
                    report.pagesLocked = true
                    report.text += String(localized: "Pages 16+: locked\n")
                } else {
                    report.text += String(localized: "Pages 16+: writable\n")
                }
                
                // Config page: byte 3 is AUTH0, the first page that needs a password.
                // The next page starts with ACCESS, whose top bit also protects reads.
                tag.sendMiFareCommand(commandPacket: Data([0x30, configPage])) { cfgResponse, cfgError in
                    if let cfgError = cfgError {
                        report.text += String(localized: "\nPassword settings unreadable")
                        completion(report)
                        return
                    }
                    guard cfgResponse.count >= 5 else {
                        report.text += String(localized: "\nPassword settings unreadable")
                        completion(report)
                        return
                    }
                    
                    let auth0 = cfgResponse[3]
                    let access = cfgResponse[4]
                    if auth0 <= configPage {
                        report.text += String(localized: "\nPassword: on from page \(auth0)\n")
                        if access & 0x80 != 0 {
                            report.text += String(localized: "Read and write protected\n")
                        } else {
                            report.text += String(localized: "Write protected\n")
                        }
                        if let firstLocked = type.dynamicLockPage, auth0 < firstLocked {
                            report.passwordProtected = true
                            report.text += String(localized: "Not writable by this app\n")
                        }
                    } else {
                        report.text += String(localized: "\nPassword: off\n")
                    }
                    completion(report)
                }
            }
        }
    }
    
    private func formatTag(_ tag: NFCMiFareTag, type: NTAGType, completion: @escaping (Bool) -> Void) {
        debugLog("Starting tag format for \(type.displayName)")
        
        // Page 3 is the capability container. Its bits can only ever be set,
        // never cleared, so leave a valid one alone and only write the value
        // that matches this tag's size when it is missing.
        tag.sendMiFareCommand(commandPacket: Data([0x30, 0x03])) { response, error in
            if let error = error {
                debugLog("Failed to read capability container: \(error.localizedDescription)")
                completion(false)
                return
            }
            
            let clearUserData = {
                let blankData = [UInt8](repeating: 0x00, count: TagCodec.aceWrittenBytes)
                self.writeAllPages(tag: tag, data: blankData) { success in
                    debugLog(success ? "Format complete" : "Failed to clear user data")
                    completion(success)
                }
            }
            
            if response.count >= 1 && response[0] == 0xE1 {
                debugLog("Capability container already present, leaving it unchanged")
                clearUserData()
                return
            }
            
            let ccBytes: [UInt8] = [0xE1, 0x10, type.capabilityContainerSize, 0x00]
            self.writePage(tag: tag, page: 3, data: Data(ccBytes)) { success in
                if !success {
                    debugLog("Failed to write capability container to page 3")
                    completion(false)
                    return
                }
                clearUserData()
            }
        }
    }
    
    /// Authenticates with the default passwords. A wrong password drops the
    /// tag's connection, so reconnect before trying the next one.
    private func authenticate(_ tag: NFCMiFareTag, session: NFCTagReaderSession, index: Int = 0, completion: @escaping (Bool) -> Void) {
        guard index < Self.defaultPasswords.count else {
            completion(false)
            return
        }
        
        tag.sendMiFareCommand(commandPacket: Data([0x1B] + Self.defaultPasswords[index])) { response, error in
            if error == nil && response.count >= 2 {
                debugLog("Default password \(index + 1) accepted")
                completion(true)
                return
            }
            session.connect(to: .miFare(tag)) { _ in
                self.authenticate(tag, session: session, index: index + 1, completion: completion)
            }
        }
    }
    
    /// Turns password protection off on an authenticated tag: AUTH0 back to
    /// 0xFF, then PWD, PACK and ACCESS cleared.
    private func removePassword(tag: NFCMiFareTag, type: NTAGType, completion: @escaping () -> Void) {
        guard let configPage = type.configPage else {
            completion()
            return
        }
        
        tag.sendMiFareCommand(commandPacket: Data([0x30, configPage])) { response, error in
            guard error == nil, response.count >= 4 else {
                completion()
                return
            }
            let config = Data([response[0], response[1], response[2], 0xFF])
            let blank = Data([0x00, 0x00, 0x00, 0x00])
            self.writePage(tag: tag, page: configPage, data: config) { _ in
                self.writePage(tag: tag, page: configPage + 2, data: blank) { _ in
                    self.writePage(tag: tag, page: configPage + 3, data: blank) { _ in
                        self.writePage(tag: tag, page: configPage + 1, data: blank) { _ in
                            completion()
                        }
                    }
                }
            }
        }
    }
    
    /// Reads every page for the Status screen. Stops quietly at the first
    /// page the tag refuses, which is where read protection starts.
    private func dumpMemory(tag: NFCMiFareTag, type: NTAGType, completion: @escaping (String) -> Void) {
        var lines = [String]()
        
        func readNext(_ page: Int) {
            guard page < type.totalPages, page <= 255 else {
                completion(lines.joined(separator: "\n"))
                return
            }
            tag.sendMiFareCommand(commandPacket: Data([0x30, UInt8(page)])) { response, error in
                guard error == nil, response.count >= 16 else {
                    completion(lines.joined(separator: "\n"))
                    return
                }
                let bytes = [UInt8](response)
                for offset in 0..<4 where page + offset < type.totalPages {
                    let hex = bytes[(offset * 4)..<(offset * 4 + 4)]
                        .map { String(format: "%02X", $0) }
                        .joined(separator: " ")
                    let label = type.label(forPage: page + offset)
                    lines.append(String(format: "%03d  %@  %@", page + offset, hex, label)
                        .trimmingCharacters(in: .whitespaces))
                }
                readNext(page + 4)
            }
        }
        
        readNext(0)
    }
    
    /// Works out why a write or format failed. A tag protected with a default
    /// password is unlocked and handed to `retryUnlocked`; anything else is
    /// reported to the user.
    private func handleFailure(action: String, tag: NFCMiFareTag, session: NFCTagReaderSession,
                               retryUnlocked: @escaping (NTAGType) -> Void) {
        identifyTag(tag, session: session) { type in
            self.checkLockBytes(tag: tag, type: type) { report in
                if report.passwordProtected && !self.passwordTried {
                    self.passwordTried = true
                    session.alertMessage = String(localized: "Trying default passwords...")
                    self.authenticate(tag, session: session) { unlocked in
                        if unlocked {
                            retryUnlocked(type)
                        } else {
                            self.reportFailure(action: action, type: type, report: report, session: session)
                        }
                    }
                    return
                }
                self.reportFailure(action: action, type: type, report: report, session: session)
            }
        }
    }
    
    private func reportFailure(action: String, type: NTAGType, report: TagLockReport, session: NFCTagReaderSession) {
        DispatchQueue.main.async {
            self.tagLockStatus = report.text
            if type != .unknown {
                self.tagType = type.displayName
            }
            self.playErrorHaptic()
            
            if report.passwordProtected {
                self.setStatus(String(localized: "\(action) failed: password protected"), .error)
                self.endSession(session, error: String(localized: "Password protected"))
            } else if report.pagesLocked {
                self.setStatus(String(localized: "\(action) failed: write-protected"), .error)
                self.endSession(session, error: String(localized: "Write-protected"))
            } else {
                self.setStatus(String(localized: "\(action) failed. Hold steady and retry."), .error)
                self.endSession(session, error: String(localized: "\(action) failed"))
            }
        }
    }
    
    /// Reads `count` pages from `startPage`, four pages per READ command
    private func readPages(tag: NFCMiFareTag, startPage: Int, count: Int, completion: @escaping ([UInt8]?) -> Void) {
        var allData = [UInt8]()
        let endPage = startPage + count
        var currentPage = startPage
        
        func readNextBatch() {
            guard currentPage < endPage, currentPage <= 255 else {
                completion(Array(allData.prefix(count * 4)))
                return
            }
            
            tag.sendMiFareCommand(commandPacket: Data([0x30, UInt8(currentPage)])) { response, error in
                if let error = error {
                    debugLog("Read error at page \(currentPage): \(error.localizedDescription)")
                    completion(nil)
                    return
                }
                allData.append(contentsOf: response.prefix(16))
                currentPage += 4
                readNextBatch()
            }
        }
        
        readNextBatch()
    }
    
    /// Reads tag memory from page 4, following an NDEF message past the
    /// first 144 bytes when it is longer
    private func readUserMemory(tag: NFCMiFareTag, completion: @escaping ([UInt8]?) -> Void) {
        readPages(tag: tag, startPage: 4, count: 36) { first in
            guard let first = first else {
                completion(nil)
                return
            }
            guard let needed = TagCodec.bytesToRead(startingWith: first), needed > first.count else {
                completion(first)
                return
            }
            let total = min(needed, NFCManager.maxUserBytes)
            let morePages = (total - first.count + 3) / 4
            self.readPages(tag: tag, startPage: 4 + first.count / 4, count: morePages) { rest in
                // Unreadable pages past user memory still leave the first read usable
                completion(first + (rest ?? []))
            }
        }
    }
    
    /// Makes sure an NDEF message fits, writing a capability container to a
    /// tag that has none. Reports the usable bytes, or nil on failure.
    private func prepareForNDEF(tag: NFCMiFareTag, session: NFCTagReaderSession, completion: @escaping (Int?) -> Void) {
        tag.sendMiFareCommand(commandPacket: Data([0x30, 0x03])) { response, error in
            guard error == nil, response.count >= 4 else {
                completion(nil)
                return
            }
            if response[0] == 0xE1 {
                completion(Int(response[2]) * 8)
                return
            }
            // No capability container yet. Its bits can only be set, so the
            // tag size must be known before writing one.
            self.identifyTag(tag, session: session) { type in
                guard type != .unknown else {
                    completion(nil)
                    return
                }
                let cc: [UInt8] = [0xE1, 0x10, type.capabilityContainerSize, 0x00]
                self.writePage(tag: tag, page: 3, data: Data(cc)) { success in
                    completion(success ? Int(type.capabilityContainerSize) * 8 : nil)
                }
            }
        }
    }
    
    private func writePage(tag: NFCMiFareTag, page: UInt8, data: Data, completion: @escaping (Bool) -> Void) {
        guard data.count == 4 else {
            debugLog("❌ Invalid data length: \(data.count) bytes")
            completion(false)
            return
        }
        
        var command = Data([0xA2, page]) // WRITE command
        command.append(data)
        
        tag.sendMiFareCommand(commandPacket: command) { response, error in
            if let error = error {
                debugLog("❌ Write error at page \(page): \(error.localizedDescription)")
                completion(false)
            } else {
                debugLog("✓ Page \(page) written successfully")
                completion(true)
            }
        }
    }
    
    /// Writes `data` from page 4, one page per WRITE command
    private func writeAllPages(tag: NFCMiFareTag, data: [UInt8], completion: @escaping (Bool) -> Void) {
        let pages = (data.count + 3) / 4
        debugLog("Writing \(data.count) bytes to \(pages) pages")
        performDirectWrites(tag: tag, data: data, startPage: 4, endPage: UInt8(3 + max(pages, 1)), completion: completion)
    }
    
    private func performDirectWrites(tag: NFCMiFareTag, data: [UInt8], startPage: UInt8, endPage: UInt8, completion: @escaping (Bool) -> Void) {
        debugLog("Starting page writes...")
        
        // Create array of all write operations
        var writeOperations: [(page: UInt8, data: Data)] = []
        
        for page in startPage...endPage {
            let offset = Int(page - startPage) * 4
            guard offset < data.count else { break }
            
            var pageBytes = [UInt8](repeating: 0, count: 4)
            for i in 0..<4 {
                if offset + i < data.count {
                    pageBytes[i] = data[offset + i]
                }
            }
            writeOperations.append((page: page, data: Data(pageBytes)))
        }
        
        var currentIndex = 0
        
        func writeNext() {
            guard currentIndex < writeOperations.count else {
                debugLog("✅ Write complete: \(currentIndex) pages written")
                completion(true)
                return
            }
            
            let operation = writeOperations[currentIndex]
            
            debugLog("Writing page \(operation.page): \(operation.data.map { String(format: "%02X", $0) }.joined(separator: " "))")
            
            var writeCommand = Data([0xA2, operation.page])
            writeCommand.append(operation.data)
            
            tag.sendMiFareCommand(commandPacket: writeCommand) { writeResponse, writeError in
                if let writeError = writeError {
                    debugLog("❌ Write failed at page \(operation.page): \(writeError.localizedDescription)")
                    completion(false)
                    return
                }
                
                // Check response
                if writeResponse.count > 0 && writeResponse[0] == 0x0A {
                    debugLog("✓ Page \(operation.page) ACK")
                } else if writeResponse.count > 0 {
                    let code = writeResponse[0]
                    if code == 0x00 {
                        debugLog("⚠️ Page \(operation.page) NAK - auth may have expired")
                    } else {
                        debugLog("✓ Page \(operation.page) response: \(String(format: "0x%02X", code))")
                    }
                }
                
                currentIndex += 1
                
                // Tiny delay to avoid overwhelming tag
                DispatchQueue.global().asyncAfter(deadline: .now() + 0.005) {
                    writeNext()
                }
            }
        }
        
        writeNext()
    }
}

// MARK: - NFCTagReaderSessionDelegate

extension NFCManager: NFCTagReaderSessionDelegate {
    func tagReaderSessionDidBecomeActive(_ session: NFCTagReaderSession) {
        debugLog("NFC session became active")
    }
    
    func tagReaderSession(_ session: NFCTagReaderSession, didInvalidateWithError error: Error) {
        debugLog("NFC session invalidated: \(error.localizedDescription)")
        
        DispatchQueue.main.async {
            self.isScanning = false
            guard let nfcError = error as? NFCReaderError else { return }
            
            switch nfcError.code {
            case .readerSessionInvalidationErrorUserCanceled:
                break // User canceled, no message needed
            case .readerSessionInvalidationErrorSessionTimeout:
                self.setStatus(String(localized: "Timed out. Hold the top of the iPhone on the tag."), .error)
            case .readerSessionInvalidationErrorFirstNDEFTagRead:
                break
            case .readerSessionInvalidationErrorSessionTerminatedUnexpectedly,
                 .readerSessionInvalidationErrorSystemIsBusy:
                // iOS dropped the session itself. Reopen it once before bothering the user.
                if self.canRetrySession {
                    self.sessionRetryCount += 1
                    self.setStatus(String(localized: "Retrying..."), .info)
                    DispatchQueue.main.asyncAfter(deadline: .now() + Self.sessionRetryDelay) {
                        guard self.canRestartAfterDelay else { return }
                        self.beginSession()
                    }
                } else if !self.operationFinished {
                    self.setStatus(String(localized: "NFC interrupted. Retry, or restart the iPhone."), .error)
                }
            default:
                if !self.operationFinished {
                    self.setStatus(String(localized: "NFC error: \(error.localizedDescription)"), .error)
                }
            }
        }
    }
    
    private var canRetrySession: Bool {
        if case .none = currentOperation { return false }
        return !operationFinished && sessionRetryCount < Self.maxSessionRetries
    }
    
    /// The user may have cancelled or started something else while we waited.
    private var canRestartAfterDelay: Bool {
        !operationFinished && !isScanning
    }
    
    func tagReaderSession(_ session: NFCTagReaderSession, didDetect tags: [NFCTag]) {
        guard let firstTag = tags.first else {
            session.restartPolling()
            return
        }
        
        session.connect(to: firstTag) { error in
            if let error = error {
                debugLog("Connection error: \(error.localizedDescription), restarting polling")
                session.restartPolling()
                return
            }
            
            // Handle MiFare tags (NTAG213/215/216)
            switch firstTag {
            case .miFare(let tag):
                let uid = tag.identifier
                let uidString = uid.map { String(format: "%02X", $0) }.joined(separator: ":")
                
                DispatchQueue.main.async {
                    self.tagUID = uidString
                    if self.tagType.isEmpty {
                        self.tagType = NTAGType.unknown.displayName
                    }
                    self.playDetectionHaptic()
                }
                
                // Perform operation based on current mode
                switch self.currentOperation {
                case .read:
                    self.performRead(tag: tag, session: session)
                case .write(let data):
                    self.performWrite(tag: tag, data: data, session: session)
                case .format:
                    self.performFormat(tag: tag, session: session)
                case .checkLock:
                    self.performLockCheck(tag: tag, session: session)
                case .none:
                    self.endSession(session)
                }
                
            case .iso15693(let tag):
                let uid = tag.identifier
                let uidString = uid.map { String(format: "%02X", $0) }.joined(separator: ":")
                DispatchQueue.main.async {
                    self.tagUID = uidString
                    self.tagType = "ISO 15693"
                    self.setStatus(String(localized: "Unsupported tag (ISO 15693). Use NTAG213/215/216."), .error)
                    self.playErrorHaptic()
                }
                self.endSession(session, error: String(localized: "Unsupported tag"))
                
            default:
                DispatchQueue.main.async {
                    self.setStatus(String(localized: "Unsupported tag. Use NTAG213/215/216."), .error)
                    self.playErrorHaptic()
                }
                self.endSession(session, error: String(localized: "Unsupported tag"))
            }
        }
    }
    
    private func performRead(tag: NFCMiFareTag, session: NFCTagReaderSession) {
        readUserMemory(tag: tag) { readBytes in
            guard let readBytes = readBytes else {
                if self.retryTag(session) { return }
                DispatchQueue.main.async {
                    self.setStatus(String(localized: "Read failed. Hold steady and retry."), .error)
                    self.playErrorHaptic()
                }
                self.endSession(session, error: String(localized: "Read failed"))
                return
            }
            
            // The data is safely in hand, so identifying the tag cannot cost us the read.
            self.identifyTag(tag, session: session) { type in
                DispatchQueue.main.async {
                    // Set the type first: the UI builds tag details when lastReadBytes changes
                    self.tagType = type.displayName
                    self.tagUserBytes = type.userBytes
                    self.lastReadFormat = TagCodec.decode(readBytes)?.format
                    self.lastReadBytes = readBytes
                    self.setStatus(String(localized: "Read"), .success)
                    self.playSuccessHaptic()
                }
                self.endSession(session, alert: String(localized: "Read"))
            }
        }
    }
    
    private func performWrite(tag: NFCMiFareTag, data: RFIDTagData, session: NFCTagReaderSession) {
        let format = writeFormat
        let bytes: [UInt8]
        do {
            bytes = try TagCodec.encode(data, as: format)
        } catch {
            fail(error.localizedDescription, session: session)
            return
        }
        debugLog("Writing \(format.displayName): \(data.summary), \(bytes.count) bytes")
        session.alertMessage = String(localized: "Writing...")
        
        guard format.isNDEF else {
            write(bytes, to: tag, session: session)
            return
        }
        prepareForNDEF(tag: tag, session: session) { available in
            guard let available = available else {
                if self.retryTag(session) { return }
                self.fail(String(localized: "Tag not ready for \(format.displayName). Format it, or use NTAG213/215/216."), session: session)
                return
            }
            // The message must fit within the data area the capability container declares
            guard bytes.count <= available else {
                self.fail(TagCodecError.tooLarge(needed: bytes.count, available: available).localizedDescription,
                          session: session)
                return
            }
            self.write(bytes, to: tag, session: session)
        }
    }
    
    private func fail(_ message: String, session: NFCTagReaderSession) {
        DispatchQueue.main.async {
            self.setStatus(message, .error)
            self.playErrorHaptic()
        }
        endSession(session, error: message)
    }
    
    private func write(_ bytes: [UInt8], to tag: NFCMiFareTag, session: NFCTagReaderSession) {
        writeAllPages(tag: tag, data: bytes) { success in
            guard success else {
                // Most failures are a tag that moved. Find it again and start over
                // before deciding the tag itself is the problem.
                if self.retryTag(session) { return }
                debugLog("Write failed. Checking tag protection...")
                self.handleFailure(action: String(localized: "Write"), tag: tag, session: session) { _ in
                    session.alertMessage = String(localized: "Writing...")
                    self.write(bytes, to: tag, session: session)
                }
                return
            }
            
            guard AppSettings.shared.autoVerifyEnabled else {
                DispatchQueue.main.async {
                    self.setStatus(String(localized: "Written"), .success)
                    self.lastWrittenData = self.writeData
                    self.writeCount += 1
                    self.playSuccessHaptic()
                }
                self.endSession(session, alert: String(localized: "Written"))
                return
            }
            
            // Verify while the tag is still connected. Opening a second session
            // for this used to race with the first one closing.
            session.alertMessage = String(localized: "Verifying...")
            self.verifyWrite(tag: tag, expected: bytes, session: session)
        }
    }
    
    private func verifyWrite(tag: NFCMiFareTag, expected: [UInt8], session: NFCTagReaderSession) {
        debugLog("Starting verification read...")
        
        readPages(tag: tag, startPage: 4, count: (expected.count + 3) / 4) { readBytes in
            guard let readBytes = readBytes else {
                DispatchQueue.main.async {
                    self.setStatus(String(localized: "Written, not verified. Read the tag to check."), .error)
                    self.playErrorHaptic()
                }
                self.endSession(session, error: String(localized: "Not verified"))
                return
            }
            
            // Compare everything that was written
            let bytesToCompare = min(expected.count, readBytes.count)
            var mismatchCount = 0
            for i in 0..<bytesToCompare where readBytes[i] != expected[i] {
                if mismatchCount == 0 {
                    debugLog("First mismatch at byte \(i): expected \(String(format: "%02X", expected[i])), got \(String(format: "%02X", readBytes[i]))")
                }
                mismatchCount += 1
            }
            
            if mismatchCount == 0 {
                debugLog("Verification success: all \(bytesToCompare) bytes match")
                DispatchQueue.main.async {
                    self.setStatus(String(localized: "Written and verified"), .success)
                    self.lastWrittenData = self.writeData
                    self.writeCount += 1
                    self.playSuccessHaptic()
                }
                self.endSession(session, alert: String(localized: "Verified"))
            } else {
                debugLog("Verification failed: \(mismatchCount) byte mismatches")
                DispatchQueue.main.async {
                    self.setStatus(String(localized: "Verify failed: \(mismatchCount) bytes differ"), .error)
                    self.playErrorHaptic()
                }
                self.endSession(session, error: String(localized: "Verify failed"))
            }
        }
    }
    
    private func performFormat(tag: NFCMiFareTag, session: NFCTagReaderSession) {
        identifyTag(tag, session: session) { type in
            self.format(tag, type: type, session: session)
        }
    }
    
    private func format(_ tag: NFCMiFareTag, type: NTAGType, session: NFCTagReaderSession) {
        formatTag(tag, type: type) { success in
            guard success else {
                if self.retryTag(session) { return }
                debugLog("Format failed. Checking tag protection...")
                self.handleFailure(action: String(localized: "Format"), tag: tag, session: session) { unlockedType in
                    // Formatting also takes the password off, as the Android app does
                    self.removePassword(tag: tag, type: unlockedType) {
                        self.format(tag, type: unlockedType, session: session)
                    }
                }
                return
            }
            
            DispatchQueue.main.async {
                if type != .unknown {
                    self.tagType = type.displayName
                }
                self.setStatus(String(localized: "Formatted"), .success)
                self.playSuccessHaptic()
            }
            self.endSession(session, alert: String(localized: "Formatted"))
        }
    }
    
    private func performLockCheck(tag: NFCMiFareTag, session: NFCTagReaderSession) {
        identifyTag(tag, session: session) { type in
            self.checkLockBytes(tag: tag, type: type) { report in
                let finish = { (text: String) in
                    DispatchQueue.main.async {
                        if type != .unknown {
                            self.tagType = type.displayName
                        }
                        self.tagLockStatus = text
                        self.setStatus(String(localized: "Status read"), .success)
                    }
                    self.endSession(session, alert: String(localized: "Done"))
                }
                
                guard AppSettings.shared.showDebugInfo else {
                    finish(report.text)
                    return
                }
                self.dumpMemory(tag: tag, type: type) { dump in
                    finish(dump.isEmpty ? report.text : report.text + "\nMemory\n" + dump)
                }
            }
        }
    }
}
