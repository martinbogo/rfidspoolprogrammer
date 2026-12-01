//
//  ColorPickerView.swift
//  Spool Programmer
//
//  Simplified color picker with presets and gradient
//

import SwiftUI
import PhotosUI

struct ColorPickerView: View {
    @Binding var selectedColor: Color
    @Environment(\.dismiss) var dismiss
    
    @State private var red: Double = 0.0
    @State private var green: Double = 0.0
    @State private var blue: Double = 1.0
    /// Kept so moving a slider does not make a translucent color opaque
    @State private var alpha: Double = 1.0
    @State private var hexInput = ""
    @State private var showHexAlert = false
    @State private var photoItem: PhotosPickerItem?
    @State private var showCamera = false
    @State private var samplingImage: SampledImage?
    
    let presetColors: [(name: String, color: Color)] = [
        ("Clear", Color(red: 0.95, green: 0.95, blue: 0.98, opacity: 0.95)), // Translucent/Natural filament
        ("Black", .black),
        ("White", .white),
        ("Gray", .gray),
        ("Red", .red),
        ("Orange", .orange),
        ("Yellow", .yellow),
        ("Green", .green),
        ("Cyan", Color(red: 0.0, green: 1.0, blue: 1.0)),
        ("Blue", .blue),
        ("Purple", .purple),
        ("Magenta", Color(red: 1.0, green: 0.0, blue: 1.0)),
        ("Pink", .pink),
        ("Brown", Color(red: 0.6, green: 0.4, blue: 0.2)),
        ("Lime", Color(red: 0.5, green: 1.0, blue: 0.0)),
        ("Navy", Color(red: 0.0, green: 0.0, blue: 0.5)),
        ("Teal", Color(red: 0.0, green: 0.5, blue: 0.5)),
    ]
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    // Color Preview & Hex Input
                    VStack(spacing: 16) {
                        RoundedRectangle(cornerRadius: 20)
                            .fill(selectedColor)
                            .frame(height: 120)
                            .overlay(
                                RoundedRectangle(cornerRadius: 20)
                                    .strokeBorder(Color.gray.opacity(0.3), lineWidth: 2)
                            )
                            .shadow(color: selectedColor.opacity(0.4), radius: 10, y: 5)
                        
                        // Hex Input
                        Button(action: {
                            hexInput = hexString
                            showHexAlert = true
                        }) {
                            HStack {
                                Image(systemName: "number")
                                    .foregroundColor(.secondary)
                                Text("Hex: \(hexString)")
                                    .font(.system(.body, design: .monospaced))
                                    .foregroundColor(.primary)
                                Spacer()
                                Image(systemName: "pencil.circle.fill")
                                    .foregroundColor(.blue)
                            }
                            .padding()
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(Color(.secondarySystemGroupedBackground))
                            )
                        }
                        
                        Text("RGB: \(rgbString)")
                            .font(.system(.caption, design: .monospaced))
                            .foregroundColor(.secondary)
                        
                        // Pick a color from a picture of the filament
                        HStack(spacing: 12) {
                            PhotosPicker(selection: $photoItem, matching: .images) {
                                Label("Photo", systemImage: "photo")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                            
                            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                                Button(action: { showCamera = true }) {
                                    Label("Camera", systemImage: "camera")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                    }
                    .padding(.horizontal)
                    .padding(.top, 8)
                    
                    Divider()
                    
                    // Preset Colors
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Image(systemName: "square.grid.3x3.fill")
                                .foregroundColor(.secondary)
                            Text("Presets")
                                .font(.headline)
                        }
                        .padding(.horizontal)
                        
                        LazyVGrid(columns: [
                            GridItem(.flexible()),
                            GridItem(.flexible()),
                            GridItem(.flexible()),
                            GridItem(.flexible())
                        ], spacing: 12) {
                            ForEach(presetColors, id: \.name) { preset in
                                PresetColorButton(
                                    name: preset.name,
                                    color: preset.color,
                                    isSelected: colorsMatch(preset.color, selectedColor),
                                    action: {
                                        withAnimation(.spring(response: 0.3)) {
                                            selectedColor = preset.color
                                            updateFromColor()
                                        }
                                    }
                                )
                            }
                        }
                        .padding(.horizontal)
                    }
                    
                    Divider()
                    
                    // Gradient Picker
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            Image(systemName: "paintpalette.fill")
                                .foregroundColor(.secondary)
                            Text("Custom")
                                .font(.headline)
                        }
                        .padding(.horizontal)
                        
                        VStack(spacing: 20) {
                            // Red Slider
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text("Red")
                                        .font(.subheadline)
                                        .foregroundColor(.secondary)
                                    Spacer()
                                    Text("\(Int(red * 100))%")
                                        .font(.subheadline)
                                        .foregroundColor(.secondary)
                                }
                                
                                GeometryReader { geometry in
                                    ZStack(alignment: .leading) {
                                        // Pure black to pure red gradient
                                        LinearGradient(
                                            gradient: Gradient(colors: [
                                                Color(red: 0, green: 0, blue: 0),
                                                Color(red: 1, green: 0, blue: 0),
                                            ]),
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                        .frame(height: 40)
                                        .cornerRadius(20)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 20)
                                                .strokeBorder(Color.gray.opacity(0.3), lineWidth: 1)
                                        )
                                        
                                        // Thumb
                                        Circle()
                                            .fill(Color(red: red, green: 0, blue: 0))
                                            .frame(width: 32, height: 32)
                                            .overlay(
                                                Circle()
                                                    .strokeBorder(Color.white, lineWidth: 3)
                                                    .shadow(color: .black.opacity(0.3), radius: 3, y: 1)
                                            )
                                            .offset(x: CGFloat(red) * (geometry.size.width - 32))
                                    }
                                    .frame(height: 40)
                                    .gesture(
                                        DragGesture(minimumDistance: 0)
                                            .onChanged { value in
                                                let width = geometry.size.width - 32
                                                red = min(max(0, Double(value.location.x - 16) / width), 1.0)
                                                updateColor()
                                            }
                                    )
                                }
                                .frame(height: 40)
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("Blue")
                            .accessibilityValue("\(Int(blue * 100)) percent")
                            .accessibilityAdjustableAction { adjust(&blue, $0) }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("Green")
                            .accessibilityValue("\(Int(green * 100)) percent")
                            .accessibilityAdjustableAction { adjust(&green, $0) }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("Red")
                            .accessibilityValue("\(Int(red * 100)) percent")
                            .accessibilityAdjustableAction { adjust(&red, $0) }
                            
                            // Green Slider
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text("Green")
                                        .font(.subheadline)
                                        .foregroundColor(.secondary)
                                    Spacer()
                                    Text("\(Int(green * 100))%")
                                        .font(.subheadline)
                                        .foregroundColor(.secondary)
                                }
                                
                                GeometryReader { geometry in
                                    ZStack(alignment: .leading) {
                                        // Pure black to pure green gradient
                                        LinearGradient(
                                            gradient: Gradient(colors: [
                                                Color(red: 0, green: 0, blue: 0),
                                                Color(red: 0, green: 1, blue: 0),
                                            ]),
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                        .frame(height: 40)
                                        .cornerRadius(20)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 20)
                                                .strokeBorder(Color.gray.opacity(0.3), lineWidth: 1)
                                        )
                                        
                                        // Thumb
                                        Circle()
                                            .fill(Color(red: 0, green: green, blue: 0))
                                            .frame(width: 32, height: 32)
                                            .overlay(
                                                Circle()
                                                    .strokeBorder(Color.white, lineWidth: 3)
                                                    .shadow(color: .black.opacity(0.3), radius: 3, y: 1)
                                            )
                                            .offset(x: CGFloat(green) * (geometry.size.width - 32))
                                    }
                                    .frame(height: 40)
                                    .gesture(
                                        DragGesture(minimumDistance: 0)
                                            .onChanged { value in
                                                let width = geometry.size.width - 32
                                                green = min(max(0, Double(value.location.x - 16) / width), 1.0)
                                                updateColor()
                                            }
                                    )
                                }
                                .frame(height: 40)
                            }
                            
                            // Blue Slider
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text("Blue")
                                        .font(.subheadline)
                                        .foregroundColor(.secondary)
                                    Spacer()
                                    Text("\(Int(blue * 100))%")
                                        .font(.subheadline)
                                        .foregroundColor(.secondary)
                                }
                                
                                GeometryReader { geometry in
                                    ZStack(alignment: .leading) {
                                        // Pure black to pure blue gradient
                                        LinearGradient(
                                            gradient: Gradient(colors: [
                                                Color(red: 0, green: 0, blue: 0),
                                                Color(red: 0, green: 0, blue: 1),
                                            ]),
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                        .frame(height: 40)
                                        .cornerRadius(20)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 20)
                                                .strokeBorder(Color.gray.opacity(0.3), lineWidth: 1)
                                        )
                                        
                                        // Thumb
                                        Circle()
                                            .fill(Color(red: 0, green: 0, blue: blue))
                                            .frame(width: 32, height: 32)
                                            .overlay(
                                                Circle()
                                                    .strokeBorder(Color.white, lineWidth: 3)
                                                    .shadow(color: .black.opacity(0.3), radius: 3, y: 1)
                                            )
                                            .offset(x: CGFloat(blue) * (geometry.size.width - 32))
                                    }
                                    .frame(height: 40)
                                    .gesture(
                                        DragGesture(minimumDistance: 0)
                                            .onChanged { value in
                                                let width = geometry.size.width - 32
                                                blue = min(max(0, Double(value.location.x - 16) / width), 1.0)
                                                updateColor()
                                            }
                                    )
                                }
                                .frame(height: 40)
                            }
                        }
                        .padding(.horizontal)
                    }
                }
                .padding(.vertical)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Color")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .bold()
                }
            }
            .alert("Hex Color", isPresented: $showHexAlert) {
                TextField("#RRGGBB", text: $hexInput)
                    .textInputAutocapitalization(.characters)
                Button("Cancel", role: .cancel) { }
                Button("Apply") {
                    if let color = colorFromHex(hexInput) {
                        selectedColor = color
                        updateFromColor()
                    }
                }
            }
            .onAppear {
                updateFromColor()
            }
            .onChange(of: photoItem) { _, item in
                guard let item = item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let image = UIImage(data: data) {
                        samplingImage = SampledImage(image)
                    }
                    photoItem = nil
                }
            }
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker { image in
                    samplingImage = SampledImage(image)
                }
                .ignoresSafeArea()
            }
            .sheet(item: $samplingImage) { sampled in
                PhotoColorSampler(sampled: sampled) { color in
                    selectedColor = color
                    updateFromColor()
                }
            }
        }
    }
    
    // MARK: - Helper Functions
    
    private func updateColor() {
        selectedColor = Color(red: red, green: green, blue: blue, opacity: alpha)
    }
    
    /// VoiceOver swipe up or down on a slider
    private func adjust(_ channel: inout Double, _ direction: AccessibilityAdjustmentDirection) {
        let step = 0.05
        switch direction {
        case .increment: channel = min(1, channel + step)
        case .decrement: channel = max(0, channel - step)
        @unknown default: break
        }
        updateColor()
    }
    
    private func updateFromColor() {
        let uiColor = UIColor(selectedColor)
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        uiColor.getRed(&r, green: &g, blue: &b, alpha: &a)
        
        red = Double(r)
        green = Double(g)
        blue = Double(b)
        alpha = Double(a)
    }
    
    private func colorsMatch(_ color1: Color, _ color2: Color) -> Bool {
        let ui1 = UIColor(color1)
        let ui2 = UIColor(color2)
        
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        
        ui1.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        ui2.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        
        let tolerance: CGFloat = 0.01
        return abs(r1 - r2) < tolerance && abs(g1 - g2) < tolerance && abs(b1 - b2) < tolerance
    }
    
    private var hexString: String {
        let uiColor = UIColor(selectedColor)
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        uiColor.getRed(&r, green: &g, blue: &b, alpha: &a)
        
        return String(format: "#%02X%02X%02X",
                     Int(r * 255),
                     Int(g * 255),
                     Int(b * 255))
    }
    
    private var rgbString: String {
        let uiColor = UIColor(selectedColor)
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        uiColor.getRed(&r, green: &g, blue: &b, alpha: &a)
        
        return String(format: "R:%d G:%d B:%d",
                     Int(r * 255),
                     Int(g * 255),
                     Int(b * 255))
    }
    
    private func colorFromHex(_ hex: String) -> Color? {
        var hexSanitized = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        hexSanitized = hexSanitized.replacingOccurrences(of: "#", with: "")
        
        var rgb: UInt64 = 0
        
        guard Scanner(string: hexSanitized).scanHexInt64(&rgb) else { return nil }
        
        let r = Double((rgb & 0xFF0000) >> 16) / 255.0
        let g = Double((rgb & 0x00FF00) >> 8) / 255.0
        let b = Double(rgb & 0x0000FF) / 255.0
        
        return Color(red: r, green: g, blue: b)
    }
}

// MARK: - Photo Color Sampling

/// A photo redrawn upright at a modest size, with its pixels kept for sampling
final class SampledImage: Identifiable {
    let id = UUID()
    let image: UIImage
    private let pixels: [UInt8]
    private let width: Int
    private let height: Int
    
    init?(_ source: UIImage) {
        let longest = max(source.size.width, source.size.height)
        guard longest > 0 else { return nil }
        let scale = min(1, 1024 / longest)
        let size = CGSize(width: max(1, (source.size.width * scale).rounded()),
                          height: max(1, (source.size.height * scale).rounded()))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        // Redrawing bakes in the photo's orientation
        let upright = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            source.draw(in: CGRect(origin: .zero, size: size))
        }
        
        width = Int(size.width)
        height = Int(size.height)
        var buffer = [UInt8](repeating: 0, count: width * height * 4)
        guard let cgImage = upright.cgImage,
              let context = CGContext(data: &buffer, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        pixels = buffer
        image = upright
    }
    
    /// Average color around a point given in 0...1 image coordinates
    func color(at point: CGPoint, radius: Int = 3) -> Color {
        let cx = min(max(Int(point.x * CGFloat(width)), 0), width - 1)
        let cy = min(max(Int(point.y * CGFloat(height)), 0), height - 1)
        var r = 0, g = 0, b = 0, count = 0
        for y in max(0, cy - radius)...min(height - 1, cy + radius) {
            for x in max(0, cx - radius)...min(width - 1, cx + radius) {
                let i = (y * width + x) * 4
                r += Int(pixels[i])
                g += Int(pixels[i + 1])
                b += Int(pixels[i + 2])
                count += 1
            }
        }
        return Color(red: Double(r) / Double(count) / 255.0,
                     green: Double(g) / Double(count) / 255.0,
                     blue: Double(b) / Double(count) / 255.0)
    }
}

struct PhotoColorSampler: View {
    let sampled: SampledImage
    let onPick: (Color) -> Void
    @Environment(\.dismiss) var dismiss
    
    @State private var location: CGPoint?
    @State private var picked: Color?
    
    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                let frame = fittedFrame(in: geometry.size)
                ZStack(alignment: .topLeading) {
                    Color.black
                    Image(uiImage: sampled.image)
                        .resizable()
                        .frame(width: frame.width, height: frame.height)
                        .position(x: frame.midX, y: frame.midY)
                    
                    if let location = location, let picked = picked {
                        Circle()
                            .fill(picked)
                            .frame(width: 44, height: 44)
                            .overlay(Circle().strokeBorder(Color.white, lineWidth: 3))
                            .shadow(radius: 3)
                            .position(x: location.x, y: location.y - 40)
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0).onChanged { value in
                        guard frame.width > 0, frame.height > 0 else { return }
                        let x = min(max(value.location.x, frame.minX), frame.maxX)
                        let y = min(max(value.location.y, frame.minY), frame.maxY)
                        location = CGPoint(x: x, y: y)
                        picked = sampled.color(at: CGPoint(x: (x - frame.minX) / frame.width,
                                                           y: (y - frame.minY) / frame.height))
                    }
                )
            }
            .ignoresSafeArea(edges: .bottom)
            .navigationTitle("Tap a Color")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Use") {
                        if let picked = picked {
                            onPick(picked)
                        }
                        dismiss()
                    }
                    .bold()
                    .disabled(picked == nil)
                }
            }
        }
    }
    
    /// Where the image sits when scaled to fit
    private func fittedFrame(in size: CGSize) -> CGRect {
        let imageSize = sampled.image.size
        guard imageSize.width > 0, imageSize.height > 0, size.width > 0, size.height > 0 else { return .zero }
        let scale = min(size.width / imageSize.width, size.height / imageSize.height)
        let fitted = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(x: (size.width - fitted.width) / 2, y: (size.height - fitted.height) / 2,
                      width: fitted.width, height: fitted.height)
    }
}

struct CameraPicker: UIViewControllerRepresentable {
    let onImage: (UIImage) -> Void
    @Environment(\.dismiss) var dismiss
    
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }
    
    func updateUIViewController(_ controller: UIImagePickerController, context: Context) { }
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        
        init(_ parent: CameraPicker) {
            self.parent = parent
        }
        
        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage {
                parent.onImage(image)
            }
            parent.dismiss()
        }
        
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

// MARK: - Preset Color Button

struct PresetColorButton: View {
    let name: String
    let color: Color
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Circle()
                    .fill(color)
                    .frame(width: 50, height: 50)
                    .overlay(
                        Circle()
                            .strokeBorder(Color.gray.opacity(0.3), lineWidth: 1)
                    )
                    .overlay(
                        Circle()
                            .strokeBorder(Color.blue, lineWidth: isSelected ? 3 : 0)
                    )
                    .shadow(color: color.opacity(0.3), radius: 4, y: 2)
                
                Text(LocalizedStringKey(name))
                    .font(.caption2)
                    .foregroundColor(.primary)
                    .lineLimit(1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(LocalizedStringKey(name)))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview {
    ColorPickerView(selectedColor: .constant(.blue))
}
