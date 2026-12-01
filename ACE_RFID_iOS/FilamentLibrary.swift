//
//  FilamentLibrary.swift
//  Spool Programmer
//
//  Filament profiles from the Open Filament Database
//  (github.com/OpenFilamentCollective/open-filament-database, MIT licence)
//

import SwiftUI

// MARK: - Data

enum OFDB {
    static let brandIndexURL = URL(string: "https://api.openfilamentdatabase.org/api/v1/brands/index.json")!
    
    static func brandURL(slug: String) -> URL? {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/")
        guard let escaped = slug.addingPercentEncoding(withAllowedCharacters: allowed) else { return nil }
        return URL(string: "https://api.openfilamentdatabase.org/json/brands/\(escaped).json")
    }
    
    struct BrandIndex: Decodable {
        let brands: [BrandSummary]
    }
    
    struct BrandSummary: Decodable, Identifiable, Hashable {
        let name: String
        let slug: String
        var id: String { slug }
    }
    
    struct Brand: Decodable {
        let brand: BrandInfo
        let filaments: [Filament]
        let variants: [Variant]
        let sizes: [Size]
    }
    
    struct BrandInfo: Decodable {
        let name: String
    }
    
    struct Filament: Decodable, Identifiable, Hashable {
        let id: String
        let name: String
        let material: String?
        let min_print_temperature: Int?
        let max_print_temperature: Int?
        let min_bed_temperature: Int?
        let max_bed_temperature: Int?
    }
    
    struct Variant: Decodable, Identifiable, Hashable {
        let id: String
        let name: String
        let filament_id: String
        /// "#RRGGBB"; the schema also allows an array
        let color_hex: ColorValue?
        let discontinued: Bool?
        
        var hex: String? { color_hex?.first }
    }
    
    struct Size: Decodable {
        let variant_id: String
        let filament_weight: Double?
        let diameter: Double?
    }
    
    /// A string or an array of strings
    enum ColorValue: Decodable, Hashable {
        case single(String)
        case many([String])
        
        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let value = try? container.decode(String.self) {
                self = .single(value)
            } else {
                self = .many(try container.decode([String].self))
            }
        }
        
        var first: String? {
            switch self {
            case .single(let value): return value
            case .many(let values): return values.first
            }
        }
    }
    
    private static var cachedBrands: [BrandSummary]?
    
    static func brands() async throws -> [BrandSummary] {
        if let cached = cachedBrands { return cached }
        let (data, _) = try await URLSession.shared.data(from: brandIndexURL)
        let brands = try JSONDecoder().decode(BrandIndex.self, from: data).brands
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        cachedBrands = brands
        return brands
    }
    
    static func brand(slug: String) async throws -> Brand {
        guard let url = brandURL(slug: slug) else { throw URLError(.badURL) }
        let (data, _) = try await URLSession.shared.data(from: url)
        return try JSONDecoder().decode(Brand.self, from: data)
    }
    
    /// Our material name for a database filament, preferring the names the
    /// Anycubic slicer knows
    static func materialType(for filament: Filament) -> FilamentType {
        let material = (filament.material ?? "").trimmingCharacters(in: .whitespaces)
        let name = filament.name.lowercased()
        if material.uppercased() == "PLA" {
            if name.contains("plus") || name.contains("pla+") { return .plaPlus }
            if name.contains("high speed") || name.contains("high-speed") || name.contains("hyper") { return .plaHighSpeed }
            if name.contains("cf") || name.contains("carbon") { return .plaCF }
            let modifiers: [(String, FilamentType)] = [("matte", .plaMatte), ("silk", .plaSilk), ("galaxy", .plaGalaxy),
                                                       ("glow", .plaGlow), ("marble", .plaMarble), ("metal", .plaMetal)]
            if let match = modifiers.first(where: { name.contains($0.0) }) { return match.1 }
        }
        if material.uppercased() == "PETG" && (name.contains("cf") || name.contains("carbon")) {
            return .petgCF
        }
        return material.isEmpty ? .pla : FilamentType(material)
    }
}

// MARK: - Views

/// Brands, then product lines, then colours
struct FilamentLibraryView: View {
    @ObservedObject var database: FilamentDatabase
    /// The saved profile, the colour and the net filament weight in grams
    let onPick: (FilamentProfile, Color, Int?) -> Void
    @Environment(\.dismiss) var dismiss
    
    @State private var brands: [OFDB.BrandSummary] = []
    @State private var loading = true
    @State private var failed = false
    @State private var search = ""
    
    private var matches: [OFDB.BrandSummary] {
        let query = search.trimmingCharacters(in: .whitespaces)
        return query.isEmpty ? brands : brands.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }
    
    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(matches) { brand in
                        NavigationLink(brand.name, value: brand)
                    }
                } footer: {
                    if !brands.isEmpty {
                        Text("Data: Open Filament Database")
                    }
                }
            }
            .overlay {
                if loading {
                    ProgressView()
                } else if failed {
                    LoadFailedView { Task { await load() } }
                } else if matches.isEmpty {
                    Text("No Matches").foregroundColor(.secondary)
                }
            }
            .searchable(text: $search)
            .navigationTitle("Library")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: OFDB.BrandSummary.self) { brand in
                BrandFilamentsView(summary: brand, database: database) { profile, color, grams in
                    onPick(profile, color, grams)
                    dismiss()
                }
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }
                }
            }
            .task { await load() }
        }
    }
    
    private func load() async {
        loading = true
        failed = false
        do {
            brands = try await OFDB.brands()
        } catch {
            failed = true
        }
        loading = false
    }
}

struct LoadFailedView: View {
    let retry: () -> Void
    
    var body: some View {
        VStack(spacing: 12) {
            Text("Couldn't Load")
                .font(.headline)
            Text("Check your connection.")
                .font(.subheadline)
                .foregroundColor(.secondary)
            Button("Retry", action: retry)
                .buttonStyle(.bordered)
        }
    }
}

struct BrandFilamentsView: View {
    let summary: OFDB.BrandSummary
    @ObservedObject var database: FilamentDatabase
    let onPick: (FilamentProfile, Color, Int?) -> Void
    
    @State private var brand: OFDB.Brand?
    @State private var failed = false
    
    /// Product lines grouped by material, in alphabetical order
    private var groups: [(material: String, filaments: [OFDB.Filament])] {
        guard let brand = brand else { return [] }
        let grouped = Dictionary(grouping: brand.filaments) { $0.material ?? "Other" }
        return grouped.keys.sorted().map { key in
            (key, grouped[key]!.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending })
        }
    }
    
    var body: some View {
        List {
            ForEach(groups, id: \.material) { group in
                Section(group.material) {
                    ForEach(group.filaments) { filament in
                        NavigationLink(value: filament) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(filament.name)
                                if let low = filament.min_print_temperature, let high = filament.max_print_temperature {
                                    Text("\(low)-\(high)°C")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                            }
                        }
                    }
                }
            }
        }
        .overlay {
            if failed {
                LoadFailedView { Task { await load() } }
            } else if brand == nil {
                ProgressView()
            }
        }
        .navigationTitle(summary.name)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: OFDB.Filament.self) { filament in
            if let brand = brand {
                FilamentVariantsView(brand: brand, filament: filament, database: database, onPick: onPick)
            }
        }
        .task {
            if brand == nil { await load() }
        }
    }
    
    private func load() async {
        failed = false
        do {
            brand = try await OFDB.brand(slug: summary.slug)
        } catch {
            failed = true
        }
    }
}

struct FilamentVariantsView: View {
    let brand: OFDB.Brand
    let filament: OFDB.Filament
    @ObservedObject var database: FilamentDatabase
    let onPick: (FilamentProfile, Color, Int?) -> Void
    
    private var variants: [OFDB.Variant] {
        brand.variants
            .filter { $0.filament_id == filament.id }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
    
    private var type: FilamentType { OFDB.materialType(for: filament) }
    
    var body: some View {
        List {
            Section {
                LabeledContent("Type", value: type.rawValue)
                if !type.isAnycubicType {
                    Text("Not an Anycubic material type.")
                        .font(.caption)
                        .foregroundColor(.orange)
                }
            }
            
            Section("Colors") {
                ForEach(variants) { variant in
                    Button(action: { pick(variant) }) {
                        HStack(spacing: 12) {
                            RoundedRectangle(cornerRadius: 6)
                                .fill(variant.hex.flatMap(Color.init(hexRGB:)) ?? .gray)
                                .frame(width: 28, height: 28)
                                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.gray.opacity(0.3), lineWidth: 1))
                                .accessibilityHidden(true)
                            Text(variant.name)
                                .foregroundColor(.primary)
                            Spacer()
                            if variant.discontinued == true {
                                Text("Discontinued")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            
            if variants.isEmpty {
                Button("Use Without Color") { pick(nil) }
            }
        }
        .navigationTitle(filament.name)
        .navigationBarTitleDisplayMode(.inline)
    }
    
    private func pick(_ variant: OFDB.Variant?) {
        let defaults = TemperatureSettings.defaultTemperatures(for: type)
        let temps = TemperatureSettings(
            extruderMin: filament.min_print_temperature ?? defaults.extruderMin,
            extruderMax: filament.max_print_temperature ?? defaults.extruderMax,
            bedMin: filament.min_bed_temperature ?? defaults.bedMin,
            bedMax: filament.max_bed_temperature ?? defaults.bedMax
        ).normalized()
        
        let brandName = brand.brand.name
        let profile: FilamentProfile
        if var existing = database.profiles.first(where: {
            $0.brand == brandName && $0.type == type && $0.productLine == filament.name
        }) {
            existing.temperatures = temps
            database.updateProfile(existing)
            profile = existing
        } else {
            let created = FilamentProfile(name: "\(brandName) \(filament.name)", brand: brandName, type: type,
                                          sku: "", temperatures: temps, isCustom: true, productLine: filament.name)
            database.addProfile(created)
            profile = database.profiles.last ?? created
        }
        
        let color = variant?.hex.flatMap(Color.init(hexRGB:)) ?? .gray
        let grams = variant.flatMap { v in brand.sizes.first { $0.variant_id == v.id }?.filament_weight }.map { Int($0) }
        onPick(profile, color, grams)
    }
}
