import AppKit
import CoreImage.CIFilterBuiltins
import SwiftUI

struct QRMakerView: View {
    let context: ToolContext

    @State private var content = ""

    private var qrImage: NSImage? {
        guard !content.isEmpty,
              let data = content.data(using: .utf8) else { return nil }
        let filter = CIFilter.qrCodeGenerator()
        filter.message = data
        filter.correctionLevel = "M"
        guard let output = filter.outputImage,
              let cgImage = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
    }

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Text(L10n.tr("QR Maker"))
                    .font(.headline)
                Spacer()
                Button(L10n.tr("Close"), systemImage: "xmark", action: context.close)
                    .labelStyle(.iconOnly)
                    .help(L10n.tr("Close QR Maker"))
            }

            TextField(L10n.tr("Enter text or a link"), text: $content)
                .textFieldStyle(.roundedBorder)

            Group {
                if let qrImage {
                    Image(nsImage: qrImage)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .padding(10)
                        .background(.white, in: RoundedRectangle(cornerRadius: 8))
                } else {
                    Image(systemName: "qrcode")
                        .resizable()
                        .scaledToFit()
                        .foregroundStyle(.tertiary)
                        .padding(38)
                }
            }
            .frame(width: 170, height: 170)

            Button(L10n.tr("Save as PNG"), systemImage: "square.and.arrow.down", action: saveQR)
                .disabled(qrImage == nil)

            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding(12)
    }

    private func saveQR() {
        guard let qrImage,
              let tiffData = qrImage.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiffData),
              let pngData = bitmap.representation(using: .png, properties: [:]) else { return }

        let panel = NSSavePanel()
        panel.nameFieldStringValue = "QR Code.png"
        panel.allowedContentTypes = [.png]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? pngData.write(to: url, options: .atomic)
    }
}
