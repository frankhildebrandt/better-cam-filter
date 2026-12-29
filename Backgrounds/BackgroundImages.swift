import Foundation
import ImageIO
import UniformTypeIdentifiers
import zlib

/// Keep disk access and ImageIO off the main actor. Decode one picture at a time,
/// including when a grid of library thumbnails first comes into view.
actor BackgroundImages {
    static let shared = BackgroundImages()
    // The camera outputs up to 3840 × 2160. Bound the working set for large photos.
    static let maximumDimension = 4096

    struct Prepared: Sendable {
        let image: CGImage
        let png: Data
    }

    func read(_ url: URL, maxDimension: Int = maximumDimension) throws -> CGImage {
        try read(url, maxDimension: maxDimension, input: maxDimension < Self.maximumDimension ? .thumbnail : .external)
    }

    func readPNG(_ url: URL) throws -> CGImage {
        try read(url, maxDimension: Self.maximumDimension, input: .libraryPNG)
    }

    static func isReadablePNG(_ data: Data) -> Bool {
        decode(data, maxDimension: 16, input: .libraryPNG) != nil
    }

    private enum Input { case external, libraryPNG, thumbnail }

    private func read(_ url: URL, maxDimension: Int, input: Input) throws -> CGImage {
        try Task.checkCancellation()
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe),
              let image = Self.decode(data, maxDimension: maxDimension, input: input) else {
            throw BackgroundError.message("„\(url.lastPathComponent)“ ist kein lesbares Bild.")
        }
        return image
    }

    func prepare(_ url: URL) throws -> Prepared {
        try prepare(read(url))
    }

    func prepare(_ data: Data) throws -> Prepared {
        try Task.checkCancellation()
        guard let image = Self.decode(data, maxDimension: Self.maximumDimension, input: .external) else {
            throw BackgroundError.message("Das erzeugte Bild konnte nicht geöffnet werden.")
        }
        return try prepare(image)
    }

    func references(_ urls: [URL], addingTo existing: BackgroundReferences = .init()) throws -> [BackgroundAssetImport] {
        var references = existing
        return try urls.map { url in
            try autoreleasepool {
                let png = try prepare(url).png
                try references.include(size: png.count)
                return BackgroundAssetImport(name: url.lastPathComponent, data: png, fileExtension: "png")
            }
        }
    }

    private static func decode(_ data: Data, maxDimension: Int, input: Input) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let type = CGImageSourceGetType(source) as String? else { return nil }
        if type == UTType.png.identifier {
            guard completePNG(data, verifyChecksums: input != .thumbnail) else { return nil }
        } else if input == .libraryPNG { return nil }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxDimension
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete else { return nil }
        return image
    }

    /// ImageIO can report a complete (blank) thumbnail even for a truncated PNG.
    /// Check chunk boundaries before decoding. Grid previews skip scanning the payloads.
    private static func completePNG(_ data: Data, verifyChecksums: Bool) -> Bool {
        data.withUnsafeBytes { bytes in
            guard bytes.count >= 8, bytes.loadUnaligned(as: UInt64.self).bigEndian == 0x8950_4E47_0D0A_1A0A,
                  let base = bytes.bindMemory(to: UInt8.self).baseAddress else { return false }
            func word(_ offset: Int) -> UInt32 {
                bytes.loadUnaligned(fromByteOffset: offset, as: UInt32.self).bigEndian
            }

            var offset = 8
            var hasPixels = false
            while bytes.count - offset >= 12 {
                let length = Int(word(offset))
                guard length <= Int(Int32.max), length <= bytes.count - offset - 12 else { return false }
                let type = word(offset + 4)
                // The CRC covers the four-byte chunk type and its payload.
                if verifyChecksums {
                    let checksum = crc32(0, base + offset + 4, UInt32(length + 4))
                    guard checksum == word(offset + 8 + length) else { return false }
                }
                if type == 0x4948_4452 { // IHDR
                    guard offset == 8, length == 13 else { return false }
                } else if offset == 8 { return false }
                if type == 0x4944_4154, length > 0 { hasPixels = true } // IDAT
                offset += length + 12
                if type == 0x4945_4E44 { // IEND
                    return length == 0 && hasPixels && offset == bytes.count
                }
            }
            return false
        }
    }

    private func prepare(_ image: CGImage) throws -> Prepared {
        try Task.checkCancellation()
        // Encode the oriented pixels alone. Do not copy the original file's EXIF or GPS data.
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            throw BackgroundError.message("Das Bild konnte nicht als PNG gespeichert werden.")
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw BackgroundError.message("Das Bild konnte nicht als PNG gespeichert werden.")
        }
        return Prepared(image: image, png: data as Data)
    }
}
