//
//  SpoolInventory.swift
//  Spool Programmer
//
//  A local list of the spools that have been tagged
//

import SwiftUI

// MARK: - Model

/// One tagged spool. Holds what was written plus what only the owner knows:
/// where it is and how much is left.
struct SpoolRecord: Identifiable, Codable, Hashable {
    var id = UUID()
    var tagUID: String
    var format: String
    var sku: String
    var brand: String
    var material: String
    var colorHex: String
    var alpha: Double
    var temperatures: TemperatureSettings
    var diameter: Int
    var lengthMeters: Int
    var remainingGrams: Int
    var location: String = ""
    var spoolmanID: String = ""
    var updated: Date
    
    init(data: RFIDTagData, uid: String, format: String) {
        tagUID = uid
        self.format = format
        sku = data.sku
        brand = data.brand
        material = data.material
        colorHex = data.color.hexRGB
        alpha = data.color.alphaComponent
        temperatures = data.temperatures
        diameter = data.diameter
        lengthMeters = data.lengthMeters
        remainingGrams = SpoolSize.grams(forLength: data.lengthMeters)
        updated = Date()
    }
    
    var color: Color {
        (Color(hexRGB: colorHex) ?? .gray).opacity(alpha)
    }
    
    var tagData: RFIDTagData {
        RFIDTagData(sku: sku, brand: brand, material: material, color: color,
                    temperatures: temperatures, diameter: diameter, lengthMeters: lengthMeters)
    }
    
    var title: String {
        "\(TagBrand.displayName(for: brand)) \(material)".trimmingCharacters(in: .whitespaces)
    }
    
    /// What a label's QR code carries: a Spoolman link when there is a
    /// numeric Spoolman ID, otherwise the SKU, otherwise the name.
    var qrPayload: String {
        let id = spoolmanID.trimmingCharacters(in: .whitespaces)
        if !id.isEmpty, id.allSatisfy({ $0.isASCII && $0.isNumber }) {
            return "web+spoolman:s-\(id)"
        }
        return sku.isEmpty ? title : sku
    }
}

/// Spools saved as a JSON file in Application Support
final class SpoolInventory: ObservableObject {
    @Published private(set) var spools: [SpoolRecord] = []
    
    private let fileURL: URL
    
    init(fileURL: URL? = nil) {
        if let fileURL = fileURL {
            self.fileURL = fileURL
        } else {
            let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            self.fileURL = folder.appendingPathComponent("spools.json")
        }
        if let data = try? Data(contentsOf: self.fileURL),
           let saved = try? JSONDecoder().decode([SpoolRecord].self, from: data) {
            spools = saved
        }
    }
    
    private func save() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(spools) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
    
    /// Adds a spool, or refreshes the one already recorded for this tag.
    /// Location and Spoolman ID survive a rewrite of the same tag.
    @discardableResult
    func record(_ data: RFIDTagData, uid: String, format: String) -> SpoolRecord {
        var record = SpoolRecord(data: data, uid: uid, format: format)
        if !uid.isEmpty, let index = spools.firstIndex(where: { $0.tagUID == uid }) {
            record.id = spools[index].id
            record.location = spools[index].location
            record.spoolmanID = spools[index].spoolmanID
            spools.remove(at: index)
        }
        spools.insert(record, at: 0)
        save()
        return record
    }
    
    func update(_ record: SpoolRecord) {
        guard let index = spools.firstIndex(where: { $0.id == record.id }) else { return }
        var changed = record
        changed.updated = Date()
        spools[index] = changed
        save()
    }
    
    func delete(_ record: SpoolRecord) {
        spools.removeAll { $0.id == record.id }
        save()
    }
}

// MARK: - List

struct SpoolsView: View {
    @ObservedObject var inventory: SpoolInventory
    /// Puts a spool's data back on the main screen, ready to write
    let onLoad: (SpoolRecord) -> Void
    @Environment(\.dismiss) var dismiss
    
    @State private var search = ""
    
    private var matches: [SpoolRecord] {
        let query = search.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return inventory.spools }
        return inventory.spools.filter {
            "\($0.title) \($0.sku) \($0.location) \($0.spoolmanID)".localizedCaseInsensitiveContains(query)
        }
    }
    
    var body: some View {
        NavigationStack {
            List {
                ForEach(matches) { spool in
                    NavigationLink(value: spool.id) {
                        SpoolRow(spool: spool)
                    }
                }
                .onDelete { offsets in
                    offsets.map { matches[$0] }.forEach(inventory.delete)
                }
            }
            .overlay {
                if inventory.spools.isEmpty {
                    VStack(spacing: 8) {
                        Text("No Spools")
                            .font(.headline)
                        Text("Written tags appear here.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                } else if matches.isEmpty {
                    Text("No Matches")
                        .foregroundColor(.secondary)
                }
            }
            .searchable(text: $search)
            .navigationTitle("Spools")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: UUID.self) { id in
                if let spool = inventory.spools.first(where: { $0.id == id }) {
                    SpoolDetailView(inventory: inventory, spool: spool) { record in
                        onLoad(record)
                        dismiss()
                    }
                }
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

struct SpoolRow: View {
    let spool: SpoolRecord
    
    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 6)
                .fill(spool.color)
                .frame(width: 28, height: 28)
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(Color.gray.opacity(0.3), lineWidth: 1)
                )
                .accessibilityHidden(true)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(spool.title)
                Text([spool.sku, spool.location].filter { !$0.isEmpty }.joined(separator: "  "))
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            Text("\(spool.remainingGrams) g")
                .font(.subheadline)
                .foregroundColor(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Detail

struct SpoolDetailView: View {
    @ObservedObject var inventory: SpoolInventory
    @State var spool: SpoolRecord
    let onLoad: (SpoolRecord) -> Void
    @ObservedObject private var settings = AppSettings.shared
    @Environment(\.dismiss) var dismiss
    
    @State private var confirmingDelete = false
    
    private func range(_ low: Int, _ high: Int) -> String {
        let unit = settings.temperatureUnit
        return "\(unit.convert(low))-\(unit.convert(high))\(unit.symbol)"
    }
    
    var body: some View {
        Form {
            Section("Spool") {
                LabeledContent("Remaining") {
                    HStack(spacing: 4) {
                        TextField("Remaining", value: $spool.remainingGrams, format: .number)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                        Text("g")
                            .foregroundColor(.secondary)
                    }
                }
                LabeledContent("Location") {
                    TextField("Shelf, box, printer", text: $spool.location)
                        .multilineTextAlignment(.trailing)
                }
                LabeledContent("Spoolman ID") {
                    TextField("Optional", text: $spool.spoolmanID)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                }
            }
            
            Section("Filament") {
                LabeledContent("Brand", value: TagBrand.displayName(for: spool.brand))
                LabeledContent("Type", value: spool.material)
                if !spool.sku.isEmpty {
                    LabeledContent("SKU", value: spool.sku)
                }
                LabeledContent("Color", value: spool.colorHex)
                LabeledContent("Extruder", value: range(spool.temperatures.extruderMin, spool.temperatures.extruderMax))
                LabeledContent("Bed", value: range(spool.temperatures.bedMin, spool.temperatures.bedMax))
            }
            
            Section("Tag") {
                LabeledContent("Format", value: spool.format)
                if !spool.tagUID.isEmpty {
                    LabeledContent("UID", value: spool.tagUID)
                }
                LabeledContent("Updated", value: spool.updated.formatted(date: .abbreviated, time: .shortened))
            }
            
            Section {
                Button("Load") {
                    inventory.update(spool)
                    onLoad(spool)
                }
                NavigationLink("Label") {
                    LabelView(spool: spool)
                }
                Button("Delete", role: .destructive) {
                    confirmingDelete = true
                }
            }
        }
        .navigationTitle(spool.title)
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: spool) { _, changed in
            inventory.update(changed)
        }
        .confirmationDialog("Delete spool?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                inventory.delete(spool)
                dismiss()
            }
        }
    }
}
