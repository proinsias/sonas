#if os(macOS)
    import AppKit

    public typealias PlatformImage = NSImage
#else
    import UIKit

    public typealias PlatformImage = UIImage
#endif

public extension PlatformImage {
    #if os(macOS)
        func pngData() -> Data? {
            guard let tiffRepresentation,
                  let bitmapImage = NSBitmapImageRep(data: tiffRepresentation) else { return nil }
            return bitmapImage.representation(using: .png, properties: [:])
        }

        /// Same signature as `UIImage.jpegData(compressionQuality:)`, so shared code needs no branch.
        func jpegData(compressionQuality: CGFloat) -> Data? {
            guard let tiffRepresentation,
                  let bitmapImage = NSBitmapImageRep(data: tiffRepresentation) else { return nil }
            return bitmapImage.representation(using: .jpeg, properties: [.compressionFactor: compressionQuality])
        }
    #endif
}

#if canImport(SwiftUI)
    import SwiftUI

    extension Image {
        /// Wraps a `PlatformImage` (`UIImage` / `NSImage`) so views need no `#if os(macOS)` branches.
        init(platformImage: PlatformImage) {
            #if os(macOS)
                self.init(nsImage: platformImage)
            #else
                self.init(uiImage: platformImage)
            #endif
        }
    }
#endif
