//
//  TagDetailsView.swift
//  Spool Programmer
//
//  Shows what a read found on a tag
//

import SwiftUI

struct TagDetailsView: View {
    let details: TagDetails
    /// Adds this tag to Spools; nil hides the button
    var onSave: (() -> Void)? = nil
    @State private var saved = false
    @ObservedObject private var settings = AppSettings.shared
    @Environment(\.dismiss) var dismiss
    
    private func range(_ low: Int, _ high: Int) -> String {
        let unit = settings.temperatureUnit
        return "\(unit.convert(low))-\(unit.convert(high))\(unit.symbol)"
    }
    
    private func amount(_ data: RFIDTagData) -> String {
        if let size = data.spoolSize {
            return "\(size.rawValue) (\(data.lengthMeters) m)"
        }
        return "\(SpoolSize.grams(forLength: data.lengthMeters)) g (\(data.lengthMeters) m)"
    }
    
    var body: some View {
        NavigationStack {
            List {
                if let data = details.data {
                    Section("Filament") {
                        row("Brand", TagBrand.displayName(for: data.brand))
                        row("Type", data.material)
                        if !data.sku.isEmpty {
                            row("SKU", data.sku)
                        }
                        HStack {
                            Text("Color")
                            Spacer()
                            Text(data.color.hexRGB)
                                .font(.system(.body, design: .monospaced))
                                .foregroundColor(.secondary)
                            RoundedRectangle(cornerRadius: 6)
                                .fill(data.color)
                                .frame(width: 28, height: 28)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6)
                                        .strokeBorder(Color.gray.opacity(0.3), lineWidth: 1)
                                )
                                .accessibilityHidden(true)
                        }
                        .accessibilityElement(children: .combine)
                        row("Amount", amount(data))
                    }
                    
                    Section("Temperatures") {
                        row("Extruder", range(data.temperatures.extruderMin, data.temperatures.extruderMax))
                        row("Bed", range(data.temperatures.bedMin, data.temperatures.bedMax))
                    }
                } else {
                    Section {
                        Text("Empty")
                            .foregroundColor(.secondary)
                    }
                }
                
                Section("Tag") {
                    if let format = details.format {
                        row("Format", format.displayName)
                    }
                    row("Type", details.tagType)
                    row("Capacity", "\(details.capacity) bytes")
                    HStack {
                        Text("UID")
                        Spacer()
                        Text(details.uid)
                            .font(.system(.footnote, design: .monospaced))
                            .foregroundColor(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                    row("Read", details.formattedReadDate)
                }
            }
            .navigationTitle("Tag")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    if let onSave = onSave, details.data != nil {
                        Button(saved ? "Saved" : "Save to Spools") {
                            onSave()
                            saved = true
                        }
                        .disabled(saved)
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }
    
    private func row(_ label: LocalizedStringKey, _ value: String) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(value)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    TagDetailsView(details: TagDetails(
        uid: "04:A1:B2:C3:D4:E5:F6",
        tagType: "NTAG215",
        format: .ace,
        capacity: 504,
        readDate: Date(),
        data: RFIDTagData(sku: "AHPLPBK-102", brand: "AC", material: "PLA+", color: .blue,
                          temperatures: .defaultTemperatures(for: .plaPlus), lengthMeters: 330)
    ))
}
