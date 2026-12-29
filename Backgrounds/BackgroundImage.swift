import Foundation
import ImageIO
import UniformTypeIdentifiers

struct BackgroundImage: Sendable {
    let image: CGImage
    let png: Data

    /// Read the complete file while the importer still grants access.
    static func read(_ url: URL) async throws -> BackgroundImage {
        try Task.checkCancellation()
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return try await decode(Data(contentsOf: url))
    }

    /// Apply EXIF orientation at full resolution. An upright PNG is already library-ready.
    static func decode(_ data: Data) async throws -> BackgroundImage {
        try Task.checkCancellation()
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { throw unreadable }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let orientation = properties?[kCGImagePropertyOrientation] as? UInt32 ?? CGImagePropertyOrientation.up.rawValue
        if orientation == CGImagePropertyOrientation.up.rawValue, CGImageSourceGetType(source) as String? == UTType.png.identifier {
            return try BackgroundImage(image: pixels(from: source), png: data)
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { throw unreadable }
        try Task.checkCancellation()
        let png = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(png, UTType.png.identifier as CFString, 1, nil) else {
            throw unreadable
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw BackgroundError.message("Der Hintergrund konnte nicht als PNG gespeichert werden.")
        }
        try Task.checkCancellation()
        return BackgroundImage(image: image, png: png as Data)
    }

    /// Library files are already upright. Decode eagerly so the camera never pays the PNG decoding cost.
    static func load(_ url: URL) async throws -> CGImage {
        try Task.checkCancellation()
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { throw unreadable }
        return try pixels(from: source)
    }

    private static func pixels(from source: CGImageSource) throws -> CGImage {
        let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
        guard let image = CGImageSourceCreateImageAtIndex(source, 0, options) else { throw unreadable }
        try Task.checkCancellation()
        return image
    }

    private static let unreadable = BackgroundError.message("Das Hintergrundbild konnte nicht geöffnet werden.")
}
