import CoreImage
import ImageIO

extension RoomReference {
    var preview: CGImage? {
        guard let provider = CGDataProvider(data: Data(rgba) as CFData),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// Decode the EXIF-oriented original off the main actor, then apply the camera's centered 16:9 crop.
    static func read(_ url: URL) async throws -> RoomReference {
        try Task.checkCancellation()
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1536,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let pixels = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw BackgroundError.message("Das Referenzbild konnte nicht geöffnet werden.")
        }
        try Task.checkCancellation()
        let width = AccessoryDetail.standard.rawValue
        let bounds = CGRect(x: 0, y: 0, width: width, height: width * 9 / 16)
        let image = FrameComposition.aspectFill(CIImage(cgImage: pixels), in: bounds)
        let analysis = try SegmentationAnalyzer().analyze(image)
        let frame = AccessorySamples.render(CIContext(), image: image, mask: analysis.rawPerson ?? analysis.primary, width: width)
        guard !RoomReferenceLearning.containsPerson(frame) else {
            throw BackgroundError.message("Im Referenzbild wurde eine Person erkannt. Wähle ein Bild des leeren Raums.")
        }
        guard let reference = RoomReference(width: width, height: frame.height, rgba: frame.rgba) else {
            throw BackgroundError.message("Verwende ein Kamerafoto ohne transparente Flächen.")
        }
        return reference
    }
}
