import BoardKit
import Foundation
#if canImport(ImageIO)
import ImageIO
import UniformTypeIdentifiers
#endif

/// An image the way an agent gets it. Apps limit how much a tool may return, and models can't read every format, so on a
/// Mac a large picture is scaled down and HEIC and TIFF become JPEG.
func shown(_ file: URL, as format: Picture.Format) -> (data: Data, type: String)? {
    guard let data = try? Data(contentsOf: file) else { return nil }
    let isReadable = format != .heic && format != .tiff
    if isReadable, data.count <= 500_000 { return (data, format.mimeType) }
    #if canImport(ImageIO)
    guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
    // Base64 adds a third, and Claude's desktop app stops at about 1 MB.
    for (side, quality) in [(1568, 0.8), (1200, 0.7), (800, 0.6)] {
        let size: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: side,
        ]
        let result = NSMutableData()
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, size as CFDictionary),
              let target = CGImageDestinationCreateWithData(result, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(target, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(target) else { return nil }
        if result.count <= 700_000 || side == 800 { return (result as Data, "image/jpeg") }
    }
    return nil
    #else
    return isReadable ? (data, format.mimeType) : nil
    #endif
}
