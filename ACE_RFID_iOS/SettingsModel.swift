//
//  SettingsModel.swift
//  Spool Programmer
//
//  User preferences and app settings
//

import Foundation
import SwiftUI

class AppSettings: ObservableObject {
    static let shared = AppSettings()
    
    // Settings keys
    private enum Keys {
        static let defaultSpoolSize = "defaultSpoolSize"
        static let autoVerify = "autoVerify"
        static let hapticFeedback = "hapticFeedback"
        static let temperatureUnit = "temperatureUnit"
        static let showDebugInfo = "showDebugInfo"
        static let incrementSKU = "incrementSKU"
        static let saveSpools = "saveSpools"
        static let defaultFormat = "defaultFormat"
    }
    
    @Published var defaultSpoolSize: SpoolSize {
        didSet {
            UserDefaults.standard.set(defaultSpoolSize.rawValue, forKey: Keys.defaultSpoolSize)
        }
    }
    
    @Published var autoVerifyEnabled: Bool {
        didSet {
            UserDefaults.standard.set(autoVerifyEnabled, forKey: Keys.autoVerify)
        }
    }
    
    @Published var hapticFeedbackEnabled: Bool {
        didSet {
            UserDefaults.standard.set(hapticFeedbackEnabled, forKey: Keys.hapticFeedback)
        }
    }
    
    @Published var temperatureUnit: TemperatureUnit {
        didSet {
            UserDefaults.standard.set(temperatureUnit.rawValue, forKey: Keys.temperatureUnit)
        }
    }
    
    @Published var showDebugInfo: Bool {
        didSet {
            UserDefaults.standard.set(showDebugInfo, forKey: Keys.showDebugInfo)
        }
    }
    
    /// After a successful write, advance a numbered per-spool SKU for the next tag
    @Published var incrementSKU: Bool {
        didSet {
            UserDefaults.standard.set(incrementSKU, forKey: Keys.incrementSKU)
        }
    }
    
    /// Keep a record of every written tag in Spools
    @Published var saveSpools: Bool {
        didSet {
            UserDefaults.standard.set(saveSpools, forKey: Keys.saveSpools)
        }
    }
    
    /// Format selected when the app starts
    @Published var defaultFormat: TagFormat {
        didSet {
            UserDefaults.standard.set(defaultFormat.rawValue, forKey: Keys.defaultFormat)
        }
    }
    
    init() {
        // Load saved settings or use defaults
        if let savedSize = UserDefaults.standard.string(forKey: Keys.defaultSpoolSize),
           let size = SpoolSize(rawValue: savedSize) {
            self.defaultSpoolSize = size
        } else {
            self.defaultSpoolSize = .kg1
        }
        
        self.autoVerifyEnabled = UserDefaults.standard.object(forKey: Keys.autoVerify) as? Bool ?? true
        self.hapticFeedbackEnabled = UserDefaults.standard.object(forKey: Keys.hapticFeedback) as? Bool ?? true
        
        if let savedUnit = UserDefaults.standard.string(forKey: Keys.temperatureUnit),
           let unit = TemperatureUnit(rawValue: savedUnit) {
            self.temperatureUnit = unit
        } else {
            self.temperatureUnit = .celsius
        }
        
        self.showDebugInfo = UserDefaults.standard.bool(forKey: Keys.showDebugInfo)
        self.incrementSKU = UserDefaults.standard.bool(forKey: Keys.incrementSKU)
        self.saveSpools = UserDefaults.standard.object(forKey: Keys.saveSpools) as? Bool ?? true
        self.defaultFormat = UserDefaults.standard.string(forKey: Keys.defaultFormat)
            .flatMap(TagFormat.init(rawValue:)) ?? .ace
    }
    
    func resetToDefaults() {
        defaultSpoolSize = .kg1
        autoVerifyEnabled = true
        hapticFeedbackEnabled = true
        temperatureUnit = .celsius
        showDebugInfo = false
        incrementSKU = false
        saveSpools = true
        defaultFormat = .ace
    }
}

enum TemperatureUnit: String, CaseIterable {
    case celsius = "Celsius"
    case fahrenheit = "Fahrenheit"
    
    var symbol: String {
        switch self {
        case .celsius: return "°C"
        case .fahrenheit: return "°F"
        }
    }
    
    func convert(_ celsius: Int) -> Int {
        switch self {
        case .celsius:
            return celsius
        case .fahrenheit:
            return Int(Double(celsius) * 9.0 / 5.0 + 32.0)
        }
    }
    
    func formatTemp(_ celsius: Int) -> String {
        "\(convert(celsius))\(symbol)"
    }
}
