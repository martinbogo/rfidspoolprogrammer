//
//  LabelView.swift
//  Spool Programmer
//
//  A printable spool label with a QR code
//

import SwiftUI
import CoreImage.CIFilterBuiltins

enum QRCode {
    /// A crisp QR code image, or nil when the text cannot be encoded
    static func image(for text: String, side: CGFloat = 600) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage, output.extent.width > 0 else { return nil }
        let scale = side / output.extent.width
        let scaled = output.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let cgImage = CIContext().createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}

/// The label itself, 4:3, drawn in black on white so it prints on any stock
struct SpoolLabel: View {
    let spool: SpoolRecord
    
    var body: some View {
        HStack(spacing: 16) {
            if let qr = QRCode.image(for: spool.qrPayload) {
                Image(uiImage: qr)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: 150, height: 150)
            }
            
            VStack(alignment: .leading, spacing: 6) {
                Text(TagBrand.displayName(for: spool.brand))
                    .font(.system(size: 20, weight: .semibold))
                Text(spool.material)
                    .font(.system(size: 30, weight: .bold))
                    .minimumScaleFactor(0.5)
                    .lineLimit(2)
                HStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(spool.color)
                        .frame(width: 26, height: 26)
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.black, lineWidth: 1))
                    Text(spool.colorHex)
                        .font(.system(size: 16, design: .monospaced))
                }
                Text("\(spool.temperatures.extruderMin)-\(spool.temperatures.extruderMax)°C  /  \(spool.temperatures.bedMin)-\(spool.temperatures.bedMax)°C")
                    .font(.system(size: 15))
                if !spool.sku.isEmpty {
                    Text(spool.sku)
                        .font(.system(size: 15, design: .monospaced))
                }
                if !spool.spoolmanID.isEmpty {
                    Text("Spoolman \(spool.spoolmanID)")
                        .font(.system(size: 15))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .frame(width: 400, height: 300)
        .foregroundColor(.black)
        .background(Color.white)
    }
}

struct LabelView: View {
    let spool: SpoolRecord
    
    @MainActor
    private var rendered: UIImage? {
        let renderer = ImageRenderer(content: SpoolLabel(spool: spool))
        renderer.scale = 3
        return renderer.uiImage
    }
    
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                SpoolLabel(spool: spool)
                    .scaleEffect(0.85)
                    .frame(width: 340, height: 255)
                    .overlay(Rectangle().strokeBorder(Color.gray.opacity(0.4), lineWidth: 1))
                    .accessibilityLabel("Label for \(spool.title)")
                
                HStack(spacing: 12) {
                    Button(action: printLabel) {
                        Label("Print", systemImage: "printer")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    
                    if let image = rendered {
                        ShareLink(item: Image(uiImage: image),
                                  preview: SharePreview(spool.title, image: Image(uiImage: image))) {
                            Label("Share", systemImage: "square.and.arrow.up")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding(.horizontal)
            }
            .padding(.vertical)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Label")
        .navigationBarTitleDisplayMode(.inline)
    }
    
    @MainActor
    private func printLabel() {
        guard let image = rendered else { return }
        let info = UIPrintInfo(dictionary: nil)
        info.outputType = .photo
        info.jobName = spool.title
        let controller = UIPrintInteractionController.shared
        controller.printInfo = info
        controller.printingItem = image
        controller.present(animated: true)
    }
}
