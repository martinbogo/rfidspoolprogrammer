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
    @StateObject private var inventory = SpoolInventory()
    
    @State private var selectedProfile: FilamentProfile?
    @State private var selectedColor: Color = .blue
    @State private var selectedSpoolSize: SpoolSize = AppSettings.shared.defaultSpoolSize
    @State private var selectedFormat: TagFormat = AppSettings.shared.defaultFormat
    /// SKU written for this spool only. Empty means the profile's own SKU.
    @State private var spoolSKU = ""
    /// Filament length in metres when it is not one of the standard spool sizes
    @State private var customLength: Int?
    @State private var awaitingLockStatus = false
    @State private var confirmingReset = false
    @State private var showingColorPicker = false
    @State private var showingAddFilament = false
    @State private var showingEditFilament = false
    @State private var showingLockStatus = false
    @State private var showingAbout = false
    @State private var showingSettings = false
    @State private var showingSpools = false
    @State private var showingTagDetails = false
    @State private var currentTagDetails: TagDetails?
    
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    // Hero Section - Tag Status Card
                    TagStatusCard(nfcManager: nfcManager)
                    
                    // Side by side when there is room, as on an open iPhone Duo
                    Group {
                        if horizontalSizeClass == .regular {
                            HStack(alignment: .top, spacing: 16) {
                                filamentCard
                                    .frame(maxWidth: .infinity)
                                Group {
                                    if selectedProfile != nil {
                                        spoolCard
                                    } else {
                                        Color.clear.frame(height: 1)
                                    }
                                }
                                .frame(maxWidth: .infinity)
                            }
                        } else {
                            VStack(spacing: 16) {
                                filamentCard
                                spoolCard
                            }
                        }
                    }
                    .padding(.horizontal)
                }
                .padding(.vertical)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color(.systemGroupedBackground))
            .safeAreaInset(edge: .bottom) {
                // Pinned so Write is always one tap away
                ActionButtonsCard(
                    nfcManager: nfcManager,
                    selectedFormat: selectedFormat,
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
                .padding(.horizontal)
                .padding(.top, 10)
                .padding(.bottom, 6)
                .background(.bar)
            }
            .navigationTitle("Spool Programmer")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        // Only ask when there is something to lose
                        if selectedProfile == nil && spoolSKU.isEmpty && customLength == nil {
                            resetToDefaults()
                        } else {
                            confirmingReset = true
                        }
                    } label: {
                        Label("Reset", systemImage: "arrow.counterclockwise")
                    }
                    .confirmationDialog("Clear selection?", isPresented: $confirmingReset, titleVisibility: .visible) {
                        Button("Clear", role: .destructive) {
                            resetToDefaults()
                        }
                    }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack(spacing: 16) {
                        Button {
                            showingSpools = true
                        } label: {
                            Image(systemName: "tray.full")
                        }
                        .accessibilityLabel("Spools")
                        
                        Button {
                            showingSettings = true
                        } label: {
                            Image(systemName: "gearshape")
                        }
                        .accessibilityLabel("Settings")
                        
                        Button {
                            showingAbout = true
                        } label: {
                            Image(systemName: "info.circle")
                        }
                        .accessibilityLabel("About")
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
                    TagDetailsView(details: details, onSave: {
                        if let data = details.data {
                            inventory.record(data, uid: details.uid, format: details.format?.shortName ?? "")
                        }
                    })
                }
            }
            .sheet(isPresented: $showingSpools) {
                SpoolsView(inventory: inventory, onLoad: load)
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
                guard let (format, tagData) = TagCodec.decode(bytes) else {
                    let blank = bytes.prefix(16).allSatisfy { $0 == 0 } || bytes.starts(with: [0x03, 0x00, 0xFE])
                    nfcManager.setStatus(blank ? String(localized: "Empty tag") : String(localized: "Unknown tag format"),
                                         blank ? .info : .error)
                    return
                }
                
                load(tagData)
                selectedFormat = format
                nfcManager.lastReadData = tagData
                
                // Show tag details
                currentTagDetails = TagDetails(
                    uid: nfcManager.tagUID,
                    tagType: nfcManager.tagType.isEmpty ? NTAGType.unknown.displayName : nfcManager.tagType,
                    format: format,
                    capacity: nfcManager.tagUserBytes,
                    readDate: Date(),
                    data: tagData
                )
                showingTagDetails = true
            }
            .onChange(of: nfcManager.writeCount) { _, _ in
                if settings.saveSpools, let written = nfcManager.lastWrittenData {
                    inventory.record(written, uid: nfcManager.tagUID, format: selectedFormat.shortName)
                }
                // Batch writing: move a numbered SKU on to the next spool
                if settings.incrementSKU, let next = RFIDTagData.nextSKU(after: spoolSKU) {
                    spoolSKU = next
                }
            }
        }
    }
    
    // MARK: - Cards
    
    private var filamentCard: some View {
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
            },
            onLibraryPick: { profile, color, grams in
                withAnimation(.spring(response: 0.3)) {
                    selectedProfile = profile
                    selectedColor = color
                    spoolSKU = ""
                    if let grams = grams {
                        let length = SpoolSize.length(forGrams: grams)
                        if let size = SpoolSize.allCases.first(where: { $0.lengthInMeters == length }) {
                            selectedSpoolSize = size
                            customLength = nil
                        } else {
                            customLength = length
                        }
                    }
                }
            }
        )
    }
    
    @ViewBuilder
    private var spoolCard: some View {
        if let profile = selectedProfile {
            SpoolConfigCard(
                materialType: profile.type,
                selectedFormat: $selectedFormat,
                selectedColor: $selectedColor,
                selectedSpoolSize: $selectedSpoolSize,
                spoolSKU: $spoolSKU,
                customLength: $customLength,
                profileSKU: profile.sku,
                showingColorPicker: $showingColorPicker
            )
        }
    }
    
    /// Puts tag contents on the main screen, ready to write
    private func load(_ tagData: RFIDTagData) {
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
        }
    }
    
    private func load(_ spool: SpoolRecord) {
        load(spool.tagData)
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
    
    private var hasTag: Bool { !nfcManager.tagUID.isEmpty }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(LinearGradient(
                            colors: hasTag ? [Color.blue, Color.cyan] :
                                [Color.gray.opacity(0.3), Color.gray.opacity(0.1)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ))
                        .frame(width: 44, height: 44)
                    
                    Image(systemName: hasTag ? "checkmark" : "wave.3.right")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(.white)
                }
                .accessibilityHidden(true)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(hasTag ? "Last Tag" : "No Tag")
                        .font(.headline)
                    
                    if hasTag {
                        Text("\(nfcManager.tagType)  \(nfcManager.tagUID)")
                            .font(.system(.caption, design: .monospaced))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
                
                Spacer(minLength: 0)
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
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.systemBackground))
        )
        .padding(.horizontal)
        .accessibilityElement(children: .combine)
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
    let onLibraryPick: (FilamentProfile, Color, Int?) -> Void
    
    @State private var confirmingDelete = false
    @State private var showingPicker = false
    @State private var showingLibrary = false
    
    /// A profile read from a tag stays unsaved until the user keeps it
    private func isSaved(_ profile: FilamentProfile) -> Bool {
        filamentDB.profiles.contains { $0.id == profile.id }
    }
    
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
                Button(action: { showingLibrary = true }) {
                    Image(systemName: "books.vertical")
                        .font(.title3)
                }
                .accessibilityLabel("Filament library")
                .sheet(isPresented: $showingLibrary) {
                    FilamentLibraryView(database: filamentDB, onPick: onLibraryPick)
                }
                
                Button(action: { showingAddFilament = true }) {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.blue)
                }
                .accessibilityLabel("Add filament")
            }
            
            // Profile Picker
            Button(action: { showingPicker = true }) {
                HStack {
                    (selectedProfile.map { Text(verbatim: $0.displayName) } ?? Text("Select"))
                        .foregroundColor(selectedProfile == nil ? .secondary : .primary)
                        .multilineTextAlignment(.leading)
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
            .buttonStyle(.plain)
            .accessibilityLabel("Filament, \(selectedProfile?.displayName ?? "none selected")")
            .sheet(isPresented: $showingPicker) {
                FilamentPickerView(profiles: filamentDB.profiles,
                                   selectedID: selectedProfile?.id,
                                   onSelect: onSelect)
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
                    
                    Divider()
                    
                    if isSaved(profile) {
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
                    } else {
                        // Read from a tag and not in the list yet
                        HStack(spacing: 12) {
                            Text("From tag, not saved")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Spacer()
                            Button(action: { filamentDB.addProfile(profile) }) {
                                Label("Save", systemImage: "plus")
                            }
                            .buttonStyle(.bordered)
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

// MARK: - Filament Picker

/// Profiles grouped by brand, with search
struct FilamentPickerView: View {
    let profiles: [FilamentProfile]
    let selectedID: UUID?
    let onSelect: (FilamentProfile) -> Void
    @Environment(\.dismiss) var dismiss
    
    @State private var search = ""
    
    /// Brands in the order they first appear, each with its matching profiles
    private var groups: [(brand: String, profiles: [FilamentProfile])] {
        let query = search.trimmingCharacters(in: .whitespaces)
        let matching = query.isEmpty ? profiles : profiles.filter {
            $0.displayName.localizedCaseInsensitiveContains(query)
        }
        var order = [String]()
        var byBrand = [String: [FilamentProfile]]()
        for profile in matching {
            if byBrand[profile.brand] == nil {
                order.append(profile.brand)
            }
            byBrand[profile.brand, default: []].append(profile)
        }
        return order.map { ($0, byBrand[$0] ?? []) }
    }
    
    var body: some View {
        NavigationStack {
            List {
                ForEach(groups, id: \.brand) { group in
                    Section(group.brand.isEmpty ? "No Brand" : group.brand) {
                        ForEach(group.profiles) { profile in
                            Button(action: {
                                onSelect(profile)
                                dismiss()
                            }) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(profile.lineName)
                                            .foregroundColor(.primary)
                                        if !profile.sku.isEmpty {
                                            Text(profile.sku)
                                                .font(.caption)
                                                .foregroundColor(.secondary)
                                        }
                                    }
                                    Spacer()
                                    if profile.id == selectedID {
                                        Image(systemName: "checkmark")
                                            .foregroundColor(.accentColor)
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(profile.id == selectedID ? .isSelected : [])
                        }
                    }
                }
            }
            .overlay {
                if groups.isEmpty {
                    Text("No Matches")
                        .foregroundColor(.secondary)
                }
            }
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always))
            .navigationTitle("Filament")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Spool Configuration Card

struct SpoolConfigCard: View {
    let materialType: FilamentType
    @Binding var selectedFormat: TagFormat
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
    
    /// A caution about the chosen format, when there is one
    private var formatNote: String? {
        switch selectedFormat {
        case .ace where !materialType.isAnycubicType:
            return String(localized: "Not an Anycubic material type. The slicer may refuse remote prints.")
        case .openSpool, .openTag3D:
            return String(localized: "Needs an NTAG215 or NTAG216 tag.")
        case .tigerTag where TigerTagCodec.ids(for: materialType.rawValue) == nil:
            return String(localized: "TigerTag has no code for \(materialType.rawValue).")
        case .elegoo where ElegooCodec.ids(for: materialType.rawValue) == nil:
            return String(localized: "Elegoo has no code for \(materialType.rawValue).")
        case .elegoo:
            return String(localized: "Reverse-engineered format. Only PLA is confirmed on a printer.")
        default:
            return nil
        }
    }
    
    private var amountLabel: String {
        if let length = customLength {
            return "\(grams(for: length)) g"
        }
        return selectedSpoolSize.rawValue
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label("Spool", systemImage: "gearshape.fill")
                    .font(.headline)
                Spacer()
                if TagFormat.writable.count > 1 {
                    Picker("Format", selection: $selectedFormat) {
                        ForEach(TagFormat.writable) { format in
                            Text(format.displayName).tag(format)
                        }
                    }
                    .pickerStyle(.menu)
                    .accessibilityLabel("Tag format")
                }
            }
            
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
                .accessibilityValue(selectedColor.hexRGB)
                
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
            
            if let note = formatNote {
                Label(note, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundColor(.orange)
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
    let selectedFormat: TagFormat
    let selectedProfile: FilamentProfile?
    let selectedColor: Color
    let selectedSpoolSize: SpoolSize
    let spoolSKU: String
    let customLength: Int?
    let onCheckStatus: () -> Void
    
    @State private var confirmingFormat = false
    
    var body: some View {
        VStack(spacing: 8) {
            // Primary Action - Write
            Button(action: {
                guard let profile = selectedProfile else {
                    nfcManager.setStatus(String(localized: "Select a filament"))
                    return
                }
                let tagData = RFIDTagData(
                    profile: profile,
                    color: selectedColor,
                    spoolSize: selectedSpoolSize,
                    sku: spoolSKU,
                    lengthMeters: customLength
                )
                nfcManager.startWriteSession(data: tagData, format: selectedFormat)
            }) {
                HStack {
                    Image(systemName: "square.and.arrow.down")
                        .font(.title3)
                    Text("Write")
                        .font(.headline)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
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
    let title: LocalizedStringKey
    let color: Color
    let disabled: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                Text(title)
                    .fontWeight(.medium)
            }
            .font(.subheadline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(.secondarySystemGroupedBackground))
            )
            .foregroundColor(disabled ? .gray : color)
        }
        .disabled(disabled)
        .buttonStyle(.plain)
    }
}

struct DetailRow: View {
    let icon: String
    let label: LocalizedStringKey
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
        .accessibilityElement(children: .combine)
    }
}

struct TemperatureBadge: View {
    let icon: String
    let label: LocalizedStringKey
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
        .accessibilityElement(children: .combine)
    }
}

/// A temperature that can be typed or stepped. Values are always Celsius,
/// because that is what the tag stores.
struct TemperatureRow: View {
    let label: LocalizedStringKey
    @Binding var value: Int
    let range: ClosedRange<Int>
    
    var body: some View {
        HStack {
            Text(label)
            Spacer()
            TextField(label, value: $value, format: .number)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 64)
            Text("°C")
                .foregroundColor(.secondary)
                .accessibilityHidden(true)
            Stepper(label, onIncrement: {
                value = min(value + 5, range.upperBound)
            }, onDecrement: {
                value = max(value - 5, range.lowerBound)
            })
            .labelsHidden()
        }
    }
}

extension TemperatureSettings {
    /// Limits typed values to what the tag and a printer can use, and puts
    /// each pair in order.
    func normalized() -> TemperatureSettings {
        func clamp(_ value: Int, _ upper: Int) -> Int { min(max(value, 0), upper) }
        let extruder = [clamp(extruderMin, 500), clamp(extruderMax, 500)]
        let bed = [clamp(bedMin, 200), clamp(bedMax, 200)]
        return TemperatureSettings(extruderMin: extruder.min() ?? 0, extruderMax: extruder.max() ?? 0,
                                   bedMin: bed.min() ?? 0, bedMax: bed.max() ?? 0)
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
                    TemperatureRow(label: "Extruder Min", value: $extruderMin, range: 0...500)
                    TemperatureRow(label: "Extruder Max", value: $extruderMax, range: 0...500)
                    TemperatureRow(label: "Bed Min", value: $bedMin, range: 0...200)
                    TemperatureRow(label: "Bed Max", value: $bedMax, range: 0...200)
                    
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
                                extruderMin: extruderMin, extruderMax: extruderMax,
                                bedMin: bedMin, bedMax: bedMax
                            ).normalized(),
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
                    TemperatureRow(label: "Extruder Min", value: $extruderMin, range: 0...500)
                    TemperatureRow(label: "Extruder Max", value: $extruderMax, range: 0...500)
                    TemperatureRow(label: "Bed Min", value: $bedMin, range: 0...200)
                    TemperatureRow(label: "Bed Max", value: $bedMax, range: 0...200)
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
                            extruderMin: extruderMin, extruderMax: extruderMax,
                            bedMin: bedMin, bedMax: bedMax
                        ).normalized()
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
