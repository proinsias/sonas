import CoreImage.CIFilterBuiltins
import SwiftUI

// MARK: - QRCodeView

/// A QR code for `url`, black on a white tile, `side` points wide including its quiet zone.
struct QRCodeView: View {
    let url: URL
    let side: CGFloat
    let accessibilityText: String

    /// Light margin the code needs to be scannable, in modules.
    private static let quietZoneModules: CGFloat = 4

    var body: some View {
        if let image = Self.image(for: url.absoluteString) {
            // The code's own width is `modules`; the margin on each side is `quietZoneModules`.
            let modules = image.size.width / Self.scale
            let padding = side * Self.quietZoneModules / (modules + 2 * Self.quietZoneModules)
            Image(platformImage: image)
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .padding(padding)
                // White even in dark mode: scanners need dark modules on a light background.
                .background(.white)
                .frame(width: side, height: side)
                .clipShape(RoundedRectangle(cornerRadius: Layout.spacingM, style: .continuous))
                .accessibilityLabel(accessibilityText)
        }
    }

    // MARK: Rendering

    private static let scale: CGFloat = 10

    /// Black-on-white QR code for `string` with error correction level M, scaled up without smoothing.
    static func image(for string: String) -> PlatformImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"

        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let cgImage = CIContext().createCGImage(scaled, from: scaled.extent) else { return nil }

        #if os(macOS)
            return NSImage(cgImage: cgImage, size: scaled.extent.size)
        #else
            return UIImage(cgImage: cgImage)
        #endif
    }
}
