//
//  ContentView.swift
//  ACE RFID iOS
//
//  Modern UI/UX redesign following Apple Human Interface Guidelines
//

import SwiftUI

struct ContentView: View {
    @StateObject private var filamentDB = FilamentDatabase()
    @StateObject private var nfcManager = NFCManager()
    @StateObject private var settings = AppSettings.shared
    
    @State private var selectedProfile: FilamentProfile?
    @State private var selectedColor: Color = .blue
    @State private var selectedSpoolSize: SpoolSize = AppSettings.shared.defaultSpoolSize
    /// SKU written for this spool only. Empty means the profile's own SKU.
    @State private var spoolSKU = ""
    /// Filament length in metres when it is not one of the standard spool sizes
    @State private var customLength: Int?
    @State private var awaitingLockStatus = false
    @State private var showingColorPicker = false
    @State private var showingAddFilament = false
    @State private var showingEditFilament = false
    @State private var showingLockStatus = false
    @State private var showingAbout = false
    @State private var showingSettings = false
    @State private var showingTagDetails = false
    @State private var currentTagDetails: TagDetails?
    
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    // Hero Section - Tag Status Card
                    TagStatusCard(nfcManager: nfcManager)
                    
                    // Main Content
                    VStack(spacing: 16) {
                        // Filament Selection Card
                        FilamentSelectionCard(
                            selectedProfile: $selectedProfile,
                            filamentDB: filamentDB,
                            settings: settings,
                            showingAddFilament: $showingAddFilament,
                            showingEditFilament: $showingEditFilament,
                            onSelect: { profile in
                                withAnimation(.spring(response: 0.3)) {
                                    selectedProfile = profile
                                    spoolSKU = ""
                                }
                            }
                        )
                        
                        // Spool Configuration Card
                        if let profile = selectedProfile {
                            SpoolConfigCard(
                                selectedColor: $selectedColor,
                                selectedSpoolSize: $selectedSpoolSize,
                                spoolSKU: $spoolSKU,
                                customLength: $customLength,
                                profileSKU: profile.sku,
                                showingColorPicker: $showingColorPicker
                            )
                        }
                        
                        // Action Buttons
                        ActionButtonsCard(
                            nfcManager: nfcManager,
                            selectedProfile: selectedProfile,
                            selectedColor: selectedColor,
                            selectedSpoolSize: selectedSpoolSize,
                            spoolSKU: spoolSKU,
                            customLength: customLength,
                            onCheckStatus: {
                                nfcManager.tagLockStatus = ""
                                awaitingLockStatus = true
                                nfcManager.checkTagLockStatus()
                            }
                        )
                    }
                    .padding(.horizontal)
                }
                .padding(.vertical)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Spool Programmer")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        resetToDefaults()
                    } label: {
                        Label("Reset", systemImage: "arrow.counterclockwise")
                    }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack(spacing: 16) {
                        Button {
                            showingSettings = true
                        } label: {
                            Image(systemName: "gearshape")
                        }
                        
                        Button {
                            showingAbout = true
                        } label: {
                            Image(systemName: "info.circle")
                        }
                    }
                }
            }
            .sheet(isPresented: $showingColorPicker) {
                ColorPickerView(selectedColor: $selectedColor)
            }
            .sheet(isPresented: $showingAddFilament) {
                AddFilamentView(database: filamentDB)
            }
            .sheet(isPresented: $showingEditFilament, onDismiss: {
                // The selection is a copy, so pick up what the editor saved
                if let id = selectedProfile?.id,
                   let saved = filamentDB.profiles.first(where: { $0.id == id }) {
                    selectedProfile = saved
                }
            }) {
                if let profile = selectedProfile {
                    EditFilamentView(database: filamentDB, profile: profile)
                }
            }
            .sheet(isPresented: $showingLockStatus) {
                LockStatusView(lockStatus: nfcManager.tagLockStatus)
            }
            .sheet(isPresented: $showingAbout) {
                AboutView()
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView(settings: settings, database: filamentDB)
            }
            .sheet(isPresented: $showingTagDetails) {
                if let details = currentTagDetails {
                    TagDetailsView(details: details)
                }
            }
            .onChange(of: nfcManager.tagLockStatus) { _, status in
                // Show the result once the scan has produced one, not before
                if awaitingLockStatus && !status.isEmpty {
                    awaitingLockStatus = false
                    showingLockStatus = true
                }
            }
            .onChange(of: nfcManager.isScanning) { _, scanning in
                if !scanning && nfcManager.tagLockStatus.isEmpty {
                    awaitingLockStatus = false
                }
            }
            .onChange(of: nfcManager.lastReadBytes) { _, newBytes in
                guard let bytes = newBytes else { return }
                guard let tagData = RFIDTagData.fromBytes(bytes) else {
                    nfcManager.setStatus("Empty tag")
                    return
                }
                
                let match = tagData.resolveProfile(in: filamentDB)
                withAnimation(.spring(response: 0.3)) {
                    selectedProfile = match.profile
                    selectedColor = tagData.color
                    // A SKU that differs from the saved profile belongs to this spool
                    spoolSKU = match.exactSKU ? "" : tagData.sku
                    if let size = tagData.spoolSize {
                        selectedSpoolSize = size
                        customLength = nil
                    } else {
                        customLength = tagData.lengthMeters
                    }
                    nfcManager.lastReadData = tagData
                }
                
                // Show tag details
                currentTagDetails = TagDetails(
                    uid: nfcManager.tagUID,
                    tagType: nfcManager.tagType.isEmpty ? NTAGType.unknown.displayName : nfcManager.tagType,
                    memoryUsed: 112,
                    memoryTotal: nfcManager.tagUserBytes,
                    readDate: Date(),
                    hasData: true,
                    dataType: tagData.summary
                )
                showingTagDetails = true
            }
        }
    }
    
    // MARK: - Reset to Defaults
    
    private func resetToDefaults() {
        withAnimation(.spring(response: 0.3)) {
            selectedProfile = nil
            selectedColor = .blue
            selectedSpoolSize = settings.defaultSpoolSize
            spoolSKU = ""
            customLength = nil
            nfcManager.tagUID = ""
            nfcManager.tagType = ""
            nfcManager.lastReadData = nil
            nfcManager.lastReadBytes = nil
            nfcManager.tagLockStatus = ""
            nfcManager.setStatus("")
        }
    }
}

// MARK: - Tag Status Card

struct TagStatusCard: View {
    @ObservedObject var nfcManager: NFCManager
    
    var body: some View {
        VStack(spacing: 16) {
            // Icon
            ZStack {
                Circle()
                    .fill(LinearGradient(
                        colors: nfcManager.tagUID.isEmpty ? 
                            [Color.gray.opacity(0.3), Color.gray.opacity(0.1)] :
                            [Color.blue, Color.cyan],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ))
                    .frame(width: 80, height: 80)
                
                Image(systemName: nfcManager.tagUID.isEmpty ? "wave.3.right" : "checkmark.circle.fill")
                    .font(.system(size: 36, weight: .medium))
                    .foregroundColor(.white)
            }
            .padding(.top, 8)
            
            // Status
            VStack(spacing: 4) {
                Text(nfcManager.tagUID.isEmpty ? "No Tag" : "Last Tag")
                    .font(.headline)
                    .foregroundColor(.primary)
                
                if !nfcManager.tagUID.isEmpty {
                    Text(nfcManager.tagType)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    
                    Text(nfcManager.tagUID)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            
            // Status Message
            if !nfcManager.statusMessage.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: statusStyle.icon)
                        .foregroundColor(statusStyle.color)
                        .accessibilityHidden(true)
                    
                    Text(nfcManager.statusMessage)
                        .font(.callout)
                        .foregroundColor(.primary)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color(.systemBackground))
                        .shadow(color: .black.opacity(0.05), radius: 4, y: 2)
                )
            }
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color(.systemBackground))
                .shadow(color: .black.opacity(0.1), radius: 10, y: 4)
        )
        .padding(.horizontal)
    }
    
    private var statusStyle: (icon: String, color: Color) {
        switch nfcManager.statusLevel {
        case .success: return ("checkmark.circle.fill", .green)
        case .error: return ("xmark.octagon.fill", .red)
        case .info: return ("info.circle.fill", .orange)
        }
    }
}

// MARK: - Filament Selection Card

struct FilamentSelectionCard: View {
    @Binding var selectedProfile: FilamentProfile?
    @ObservedObject var filamentDB: FilamentDatabase
    @ObservedObject var settings: AppSettings
    @Binding var showingAddFilament: Bool
    @Binding var showingEditFilament: Bool
    let onSelect: (FilamentProfile) -> Void
    
    @State private var confirmingDelete = false
    
    private func range(_ low: Int, _ high: Int) -> String {
        let unit = settings.temperatureUnit
        return "\(unit.convert(low))-\(unit.convert(high))\(unit.symbol)"
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label("Filament", systemImage: "cube.fill")
                    .font(.headline)
                Spacer()
                Button(action: { showingAddFilament = true }) {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.blue)
                }
                .accessibilityLabel("Add filament")
            }
            
            // Profile Picker
            Menu {
                ForEach(filamentDB.profiles) { profile in
                    Button(action: { onSelect(profile) }) {
                        HStack {
                            Text(profile.displayName)
                            if selectedProfile?.id == profile.id {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack {
                    Text(selectedProfile?.displayName ?? "Select")
                        .foregroundColor(selectedProfile == nil ? .secondary : .primary)
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .padding()
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color(.secondarySystemGroupedBackground))
                )
            }
            
            // Profile Details
            if let profile = selectedProfile {
                VStack(spacing: 12) {
                    Divider()
                    
                    DetailRow(icon: "building.2", label: "Brand", value: profile.brand)
                    DetailRow(icon: "tag", label: "Type", value: profile.type.rawValue)
                    if !profile.sku.isEmpty {
                        DetailRow(icon: "barcode", label: "SKU", value: profile.sku)
                    }
                    
                    Divider()
                    
                    // Temperatures
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 16) {
                            TemperatureBadge(
                                icon: "flame",
                                label: "Extruder",
                                range: range(profile.temperatures.extruderMin, profile.temperatures.extruderMax)
                            )
                            
                            TemperatureBadge(
                                icon: "square.3.layers.3d.down.left",
                                label: "Bed",
                                range: range(profile.temperatures.bedMin, profile.temperatures.bedMax)
                            )
                        }
                    }
                    
                    // Edit/Delete buttons for all profiles (users can manage their own list)
                    Divider()
                    
                    HStack(spacing: 12) {
                        Button(action: { showingEditFilament = true }) {
                            Label("Edit", systemImage: "pencil")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        
                        Button(role: .destructive, action: { confirmingDelete = true }) {
                            Label("Delete", systemImage: "trash")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .confirmationDialog("Delete \(profile.displayName)?",
                                            isPresented: $confirmingDelete,
                                            titleVisibility: .visible) {
                            Button("Delete", role: .destructive) {
                                filamentDB.deleteProfile(profile)
                                withAnimation(.spring(response: 0.3)) {
                                    selectedProfile = nil
                                }
                            }
                        }
                    }
                }
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.systemBackground))
        )
    }
}

// MARK: - Spool Configuration Card

struct SpoolConfigCard: View {
    @Binding var selectedColor: Color
    @Binding var selectedSpoolSize: SpoolSize
    @Binding var spoolSKU: String
    @Binding var customLength: Int?
    let profileSKU: String
    @Binding var showingColorPicker: Bool
    
    @State private var showingCustomAmount = false
    @State private var customGrams = ""
    /// What the user typed, kept so the label does not drift after rounding to metres
    @State private var enteredGrams: Int?
    
    private func grams(for length: Int) -> Int {
        if let entered = enteredGrams, SpoolSize.length(forGrams: entered) == length {
            return entered
        }
        return SpoolSize.grams(forLength: length)
    }
    
    private var amountLabel: String {
        if let length = customLength {
            return "\(grams(for: length)) g"
        }
        return selectedSpoolSize.rawValue
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("Spool", systemImage: "gearshape.fill")
                .font(.headline)
            
            // Color and Spool Size Side by Side
            HStack(spacing: 12) {
                // Color Picker
                Button(action: { showingColorPicker = true }) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            Image(systemName: "paintpalette")
                                .font(.caption)
                            Text("Color")
                                .font(.subheadline)
                        }
                        .foregroundColor(.secondary)
                        
                        RoundedRectangle(cornerRadius: 10)
                            .fill(selectedColor)
                            .frame(height: 50)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .strokeBorder(Color.gray.opacity(0.3), lineWidth: 1)
                            )
                    }
                    .frame(maxWidth: .infinity)
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color(.secondarySystemGroupedBackground))
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Color")
                
                // Spool Size Picker
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "scalemass")
                            .font(.caption)
                        Text("Amount")
                            .font(.subheadline)
                    }
                    .foregroundColor(.secondary)
                    
                    Menu {
                        ForEach(SpoolSize.allCases, id: \.self) { size in
                            Button(action: {
                                withAnimation(.spring(response: 0.2)) {
                                    selectedSpoolSize = size
                                    customLength = nil
                                }
                            }) {
                                HStack {
                                    Text(size.rawValue)
                                    if customLength == nil && selectedSpoolSize == size {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                        
                        Divider()
                        
                        Button(action: {
                            customGrams = customLength.map { String(grams(for: $0)) } ?? ""
                            showingCustomAmount = true
                        }) {
                            HStack {
                                Text("Custom...")
                                if customLength != nil {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    } label: {
                        HStack {
                            Text(amountLabel)
                                .foregroundColor(.primary)
                            Spacer()
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        .frame(height: 50)
                        .padding(.horizontal, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 10)
                                .fill(Color(.tertiarySystemGroupedBackground))
                        )
                    }
                    .accessibilityLabel("Amount, \(amountLabel)")
                }
                .frame(maxWidth: .infinity)
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color(.secondarySystemGroupedBackground))
                )
            }
            
            if let length = customLength {
                Text("\(length) m on tag")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            // SKU for this spool only
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "barcode")
                        .font(.caption)
                    Text("SKU")
                        .font(.subheadline)
                }
                .foregroundColor(.secondary)
                
                TextField(profileSKU.isEmpty ? "Optional" : profileSKU, text: $spoolSKU)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .padding(.horizontal, 12)
                    .frame(height: 44)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(Color(.tertiarySystemGroupedBackground))
                    )
                    .onChange(of: spoolSKU) { _, value in
                        // The tag has room for 20 bytes
                        let fitted = String(decoding: RFIDTagData.encodeText(value).prefix { $0 != 0 }, as: UTF8.self)
                        if fitted != value {
                            spoolSKU = fitted
                        }
                    }
                
                Text("This tag only")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(.secondarySystemGroupedBackground))
            )
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.systemBackground))
        )
        .alert("Custom Amount", isPresented: $showingCustomAmount) {
            TextField("Grams", text: $customGrams)
                .keyboardType(.numberPad)
            Button("Cancel", role: .cancel) { }
            Button("Set") {
                if let grams = Int(customGrams.trimmingCharacters(in: .whitespaces)), grams > 0 {
                    // The tag's length field tops out at 65535 m
                    enteredGrams = grams
                    customLength = min(SpoolSize.length(forGrams: grams), 65535)
                }
            }
        } message: {
            Text("Grams on spool")
        }
    }
}

// MARK: - Action Buttons Card

struct ActionButtonsCard: View {
    @ObservedObject var nfcManager: NFCManager
    let selectedProfile: FilamentProfile?
    let selectedColor: Color
    let selectedSpoolSize: SpoolSize
    let spoolSKU: String
    let customLength: Int?
    let onCheckStatus: () -> Void
    
    @State private var confirmingFormat = false
    
    var body: some View {
        VStack(spacing: 12) {
            // Primary Action - Write
            Button(action: {
                guard let profile = selectedProfile else {
                    nfcManager.setStatus("Select a filament")
                    return
                }
                let tagData = RFIDTagData(
                    profile: profile,
                    color: selectedColor,
                    spoolSize: selectedSpoolSize,
                    sku: spoolSKU,
                    lengthMeters: customLength
                )
                nfcManager.startWriteSession(data: tagData)
            }) {
                HStack {
                    Image(systemName: "square.and.arrow.down")
                        .font(.title3)
                    Text("Write")
                        .font(.headline)
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(
                    Group {
                        if selectedProfile == nil {
                            RoundedRectangle(cornerRadius: 14)
                                .fill(Color.gray.opacity(0.3))
                        } else {
                            RoundedRectangle(cornerRadius: 14)
                                .fill(LinearGradient(
                                    colors: [Color.blue, Color.blue.opacity(0.8)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ))
                        }
                    }
                )
                .foregroundColor(.white)
            }
            .disabled(selectedProfile == nil || nfcManager.isScanning)
            .buttonStyle(.plain)
            
            // Secondary Actions
            HStack(spacing: 12) {
                ActionButton(
                    icon: "arrow.up.doc",
                    title: "Read",
                    color: .green,
                    disabled: nfcManager.isScanning
                ) {
                    nfcManager.startReadSession()
                }
                
                ActionButton(
                    icon: "lock.shield",
                    title: "Status",
                    color: .orange,
                    disabled: nfcManager.isScanning
                ) {
                    onCheckStatus()
                }
                
                ActionButton(
                    icon: "trash",
                    title: "Format",
                    color: .red,
                    disabled: nfcManager.isScanning
                ) {
                    confirmingFormat = true
                }
            }
        }
        .confirmationDialog("Erase tag?", isPresented: $confirmingFormat, titleVisibility: .visible) {
            Button("Erase", role: .destructive) {
                nfcManager.startFormatSession()
            }
        }
    }
}

// MARK: - Supporting Views

struct ActionButton: View {
    let icon: String
    let title: String
    let color: Color
    let disabled: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.title3)
                Text(title)
                    .font(.caption)
                    .fontWeight(.medium)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(.systemBackground))
            )
            .foregroundColor(disabled ? .gray : color)
        }
        .disabled(disabled)
        .buttonStyle(.plain)
    }
}

struct DetailRow: View {
    let icon: String
    let label: String
    let value: String
    
    var body: some View {
        HStack {
            Label(label, systemImage: icon)
                .font(.subheadline)
                .foregroundColor(.secondary)
            Spacer()
            Text(value)
                .font(.subheadline)
                .fontWeight(.medium)
        }
    }
}

struct TemperatureBadge: View {
    let icon: String
    let label: String
    let range: String
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.caption)
                Text(label)
                    .font(.caption)
            }
            .foregroundColor(.secondary)
            
            Text(range)
                .font(.subheadline)
                .fontWeight(.semibold)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }
}

// MARK: - Lock Status View

struct LockStatusView: View {
    let lockStatus: String
    @Environment(\.dismiss) var dismiss
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if lockStatus.isEmpty {
                        VStack(spacing: 16) {
                            Image(systemName: "lock.slash")
                                .font(.system(size: 48))
                                .foregroundColor(.secondary)
                            
                            Text("No Status")
                                .font(.headline)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 60)
                    } else {
                        Text(lockStatus)
                            .font(.system(.body, design: .monospaced))
                            .padding()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
            }
            .navigationTitle("Status")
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

// MARK: - Add/Edit Filament Views (unchanged - keeping existing functionality)

struct AddFilamentView: View {
    @ObservedObject var database: FilamentDatabase
    @Environment(\.dismiss) var dismiss
    
    @State private var brand = ""
    @State private var selectedBrand = "Anycubic"
    @State private var useCustomBrand = false
    @State private var type: FilamentType = .pla
    @State private var sku = ""
    @State private var extruderMin = 200
    @State private var extruderMax = 220
    @State private var bedMin = 50
    @State private var bedMax = 60
    
    var body: some View {
        NavigationStack {
            Form {
                Section("Filament") {
                    Toggle("Custom Brand", isOn: $useCustomBrand)
                    
                    if useCustomBrand {
                        TextField("Brand", text: $brand)
                    } else {
                        Picker("Brand", selection: $selectedBrand) {
                            ForEach(filamentBrands, id: \.self) { brand in
                                Text(brand).tag(brand)
                            }
                        }
                    }
                    
                    Picker("Type", selection: $type) {
                        ForEach(FilamentType.allCases, id: \.self) { type in
                            Text(type.rawValue).tag(type)
                        }
                    }
                    .onChange(of: type) { _, newType in
                        // A new profile starts from the material's usual temperatures
                        let temps = TemperatureSettings.defaultTemperatures(for: newType)
                        extruderMin = temps.extruderMin
                        extruderMax = temps.extruderMax
                        bedMin = temps.bedMin
                        bedMax = temps.bedMax
                    }
                    
                    TextField("SKU", text: $sku)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                }
                
                Section("Temperatures") {
                    Stepper("Extruder Min: \(extruderMin)°C", value: $extruderMin, in: 150...300, step: 5)
                    Stepper("Extruder Max: \(extruderMax)°C", value: $extruderMax, in: 150...300, step: 5)
                    Stepper("Bed Min: \(bedMin)°C", value: $bedMin, in: 0...120, step: 5)
                    Stepper("Bed Max: \(bedMax)°C", value: $bedMax, in: 0...120, step: 5)
                    
                    Button("Defaults") {
                        let temps = TemperatureSettings.defaultTemperatures(for: type)
                        extruderMin = temps.extruderMin
                        extruderMax = temps.extruderMax
                        bedMin = temps.bedMin
                        bedMax = temps.bedMax
                    }
                }
            }
            .navigationTitle("Add Filament")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Add") {
                        let finalBrand = useCustomBrand ? brand : selectedBrand
                        let profile = FilamentProfile(
                            name: "\(finalBrand) \(type.rawValue) \(sku)",
                            brand: finalBrand,
                            type: type,
                            sku: sku,
                            temperatures: TemperatureSettings(
                                extruderMin: min(extruderMin, extruderMax),
                                extruderMax: max(extruderMin, extruderMax),
                                bedMin: min(bedMin, bedMax),
                                bedMax: max(bedMin, bedMax)
                            ),
                            isCustom: true
                        )
                        database.addProfile(profile)
                        dismiss()
                    }
                    .bold()
                    .disabled(useCustomBrand && brand.isEmpty)
                }
            }
            .onAppear {
                let temps = TemperatureSettings.defaultTemperatures(for: type)
                extruderMin = temps.extruderMin
                extruderMax = temps.extruderMax
                bedMin = temps.bedMin
                bedMax = temps.bedMax
            }
        }
    }
}

struct EditFilamentView: View {
    @ObservedObject var database: FilamentDatabase
    let profile: FilamentProfile
    @Environment(\.dismiss) var dismiss
    
    @State private var brand = ""
    @State private var type: FilamentType = .pla
    @State private var sku = ""
    @State private var extruderMin = 200
    @State private var extruderMax = 220
    @State private var bedMin = 50
    @State private var bedMax = 60
    
    var body: some View {
        NavigationStack {
            Form {
                Section("Filament") {
                    TextField("Brand", text: $brand)
                    Picker("Type", selection: $type) {
                        ForEach(FilamentType.options(including: type), id: \.self) { type in
                            Text(type.rawValue).tag(type)
                        }
                    }
                    TextField("SKU", text: $sku)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                }
                
                Section("Temperatures") {
                    Stepper("Extruder Min: \(extruderMin)°C", value: $extruderMin, in: 150...300, step: 5)
                    Stepper("Extruder Max: \(extruderMax)°C", value: $extruderMax, in: 150...300, step: 5)
                    Stepper("Bed Min: \(bedMin)°C", value: $bedMin, in: 0...120, step: 5)
                    Stepper("Bed Max: \(bedMax)°C", value: $bedMax, in: 0...120, step: 5)
                }
            }
            .navigationTitle("Edit Filament")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save") {
                        var updatedProfile = profile
                        updatedProfile.brand = brand
                        updatedProfile.type = type
                        updatedProfile.sku = sku
                        updatedProfile.name = "\(brand) \(type.rawValue) \(sku)"
                        updatedProfile.temperatures = TemperatureSettings(
                            extruderMin: min(extruderMin, extruderMax),
                            extruderMax: max(extruderMin, extruderMax),
                            bedMin: min(bedMin, bedMax),
                            bedMax: max(bedMin, bedMax)
                        )
                        database.updateProfile(updatedProfile)
                        dismiss()
                    }
                    .bold()
                    .disabled(brand.isEmpty)
                }
            }
            .onAppear {
                brand = profile.brand
                type = profile.type
                sku = profile.sku
                extruderMin = profile.temperatures.extruderMin
                extruderMax = profile.temperatures.extruderMax
                bedMin = profile.temperatures.bedMin
                bedMax = profile.temperatures.bedMax
            }
        }
    }
}

#Preview {
    ContentView()
}
