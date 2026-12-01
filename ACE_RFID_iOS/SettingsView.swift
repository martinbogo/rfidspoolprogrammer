//
//  SettingsView.swift
//  Spool Programmer
//
//  App settings and preferences screen
//

import SwiftUI
import UniformTypeIdentifiers

/// A profile backup as a JSON file
struct ProfileBackup: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    
    init(data: Data) {
        self.data = data
    }
    
    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }
    
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var database: FilamentDatabase
    @Environment(\.dismiss) var dismiss
    
    @State private var exporting = false
    @State private var importing = false
    @State private var backup = ProfileBackup(data: Data())
    @State private var backupResult = ""
    
    var body: some View {
        NavigationStack {
            List {
                                // General Settings
                Section(header: Text("General")) {
                    Picker("Default Format", selection: $settings.defaultFormat) {
                        ForEach(TagFormat.writable) { format in
                            Text(format.displayName).tag(format)
                        }
                    }
                    
                    Picker("Default Size", selection: $settings.defaultSpoolSize) {
                        ForEach(SpoolSize.allCases, id: \.self) { size in
                            Text(size.rawValue).tag(size)
                        }
                    }
                    
                    Picker("Temperature Unit", selection: $settings.temperatureUnit) {
                        ForEach(TemperatureUnit.allCases, id: \.self) { unit in
                            Text(LocalizedStringKey(unit.rawValue)).tag(unit)
                        }
                    }
                }
                
                // NFC Settings
                Section(header: Text("NFC")) {
                    Toggle("Verify After Write", isOn: $settings.autoVerifyEnabled)
                    Toggle("Haptics", isOn: $settings.hapticFeedbackEnabled)
                    Toggle("Increment SKU After Write", isOn: $settings.incrementSKU)
                    Toggle("Save Written Tags to Spools", isOn: $settings.saveSpools)
                }
                
                // Profile backup
                Section(header: Text("Profiles"), footer: Text(backupResult)) {
                    Button("Export") {
                        backup = ProfileBackup(data: database.exportData())
                        exporting = true
                    }
                    Button("Import") {
                        importing = true
                    }
                }
                
                // Advanced Settings
                Section(header: Text("Advanced")) {
                    Toggle("Memory Dump in Status", isOn: $settings.showDebugInfo)
                }
                
                // Reset Section
                Section {
                    Button(role: .destructive) {
                        settings.resetToDefaults()
                    } label: {
                        HStack {
                            Image(systemName: "arrow.counterclockwise")
                            Text("Reset Settings")
                        }
                    }
                }
                
                // App Info
                Section(header: Text("About")) {
                    HStack {
                        Text("Version")
                        Spacer()
                        Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                            .foregroundColor(.secondary)
                    }
                    
                    HStack {
                        Text("Build")
                        Spacer()
                        Text(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1")
                            .foregroundColor(.secondary)
                    }
                }
            }
            .fileExporter(isPresented: $exporting, document: backup, contentType: .json,
                          defaultFilename: "SpoolProgrammer-Profiles") { result in
                if case .failure = result {
                    backupResult = String(localized: "Export failed")
                } else {
                    backupResult = String(localized: "Exported \(database.profiles.count)")
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                guard case .success(let url) = result else { return }
                let scoped = url.startAccessingSecurityScopedResource()
                defer {
                    if scoped { url.stopAccessingSecurityScopedResource() }
                }
                do {
                    let added = try database.importProfiles(from: Data(contentsOf: url))
                    backupResult = String(localized: "Imported \(added)")
                } catch {
                    backupResult = String(localized: "Not a profile backup")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }
}

#Preview {
    SettingsView(settings: AppSettings.shared, database: FilamentDatabase())
}
