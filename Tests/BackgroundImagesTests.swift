import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import BackgroundKit

struct BackgroundImagesTests {
    @Test func referencesApplyOrientationAndDiscardCameraMetadata() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).jpg")
        defer { try? FileManager.default.removeItem(at: url) }
        let source = try backgroundJPEG(width: 48, height: 24)
        try source.write(to: url)
        let images = BackgroundImages()
        let imports = try await images.references([url])
        let reference = try #require(imports.first)
        #expect(reference.name == url.lastPathComponent)
        #expect(reference.fileExtension == "png")
        let png = try #require(CGImageSourceCreateWithData(reference.data as CFData, nil))
        #expect(CGImageSourceGetType(png) as String? == UTType.png.identifier)
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(png, 0, nil) as? [CFString: Any])
        #expect(properties[kCGImagePropertyPixelWidth] as? Int == 24)
        #expect(properties[kCGImagePropertyPixelHeight] as? Int == 48)
        #expect(properties[kCGImagePropertyGPSDictionary] == nil)
        #expect(properties[kCGImagePropertyTIFFDictionary] == nil)
        let thumbnail = try await images.read(url, maxDimension: 16)
        #expect(thumbnail.width == 8)
        #expect(thumbnail.height == 16)
    }

    @Test func bothImportAndGeneratedDataProduceBoundedPNGFiles() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).jpg")
        defer { try? FileManager.default.removeItem(at: url) }
        let source = try backgroundJPEG(width: BackgroundImages.maximumDimension * 2, height: 32)
        try source.write(to: url)
        let images = BackgroundImages()
        let imported = try await images.prepare(url)
        let generated = try await images.prepare(source)
        #expect(imported.image.width == 16)
        #expect(imported.image.height == BackgroundImages.maximumDimension)
        #expect(generated.png == imported.png)
        let reopened = try await images.prepare(generated.png)
        #expect(reopened.image.width == imported.image.width)
        #expect(reopened.image.height == imported.image.height)
        try imported.png.write(to: url, options: .atomic)
        let loaded = try await images.readPNG(url)
        #expect(loaded.width == imported.image.width && loaded.height == imported.image.height)
    }

    @Test func invalidInputsAreRejected() async {
        let images = BackgroundImages()
        await #expect(throws: BackgroundError.self) { try await images.prepare(Data([0, 1, 2])) }
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        await #expect(throws: BackgroundError.self) { try await images.references([missing]) }
        await #expect(throws: BackgroundError.self) { try await images.readPNG(missing) }
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await images.prepare(Data())
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    @Test func partialPNGIsRejectedForImagesReferencesAndThumbnails() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).png")
        defer { try? FileManager.default.removeItem(at: url) }
        let images = BackgroundImages()
        let photo = try backgroundJPEG(width: 48, height: 24)
        let png = try await images.prepare(photo).png
        try png.write(to: url)
        #expect(try await images.readPNG(url).height == 48)
        #expect(try await images.read(url, maxDimension: 16).height == 16)

        // Even a missing IEND can leave ImageIO reporting a successful decode.
        for partial in [png.prefix(png.count / 2), png.dropLast(12), png.dropLast()] {
            try partial.write(to: url, options: .atomic)
            await #expect(throws: BackgroundError.self) { try await images.readPNG(url) }
            await #expect(throws: BackgroundError.self) { try await images.read(url, maxDimension: 16) }
            await #expect(throws: BackgroundError.self) { try await images.prepare(url) }
            await #expect(throws: BackgroundError.self) { try await images.prepare(partial) }
            await #expect(throws: BackgroundError.self) { try await images.references([url]) }
        }

        // External imports use the image format, while the library requires a PNG.
        try photo.write(to: url, options: .atomic)
        #expect(try await images.prepare(url).image.height == 48)
        await #expect(throws: BackgroundError.self) { try await images.readPNG(url) }
    }

    @Test func pngChecksIncludeChunkBoundsAndPixelChecksums() async throws {
        let images = BackgroundImages()
        let png = try await images.prepare(backgroundJPEG(width: 48, height: 24)).png
        let pixels = try #require(png.range(of: Data("IDAT".utf8)))
        var damaged = png
        damaged[pixels.upperBound] ^= 1
        var oversized = png
        oversized.replaceSubrange((pixels.lowerBound - 4)..<pixels.lowerBound, with: [255, 255, 255, 255])
        let missingPixels = png.prefix(pixels.lowerBound - 4) + png.suffix(12)
        for invalid in [damaged, oversized, missingPixels, png + Data([1])] {
            await #expect(throws: BackgroundError.self) { try await images.prepare(invalid) }
        }
    }

    @Test func multipleImportsRespectTheRemainingProfileBudget() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).jpg")
        defer { try? FileManager.default.removeItem(at: url) }
        try backgroundJPEG(width: 48, height: 24).write(to: url)
        let images = BackgroundImages()
        let bytes = try await images.prepare(url).png.count
        var existing = BackgroundReferences()
        try existing.include(size: BackgroundReferences.maximumBytes - bytes)
        #expect(try await images.references([url], addingTo: existing).count == 1)
        await #expect(throws: BackgroundError.self) {
            try await images.references([url, url], addingTo: existing)
        }
    }
}

/// An oriented photo with camera and location metadata, generated entirely in memory.
func backgroundJPEG(width: Int, height: Int) throws -> Data {
    let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                         bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                         bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
    context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    // Keep enough detail that cutting the normalized PNG in half interrupts the pixel stream.
    for step in 0..<16 {
        context.setFillColor(red: CGFloat(step) / 16, green: 0, blue: 0.5, alpha: 1)
        context.fill(CGRect(x: step * 2, y: step, width: 10, height: 6))
    }
    let image = try #require(context.makeImage())
    let data = NSMutableData()
    let destination = try #require(CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil))
    let properties: [CFString: Any] = [
        kCGImagePropertyOrientation: 6,
        kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 30, kCGImagePropertyGPSLatitudeRef: "N"],
        kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFMake: "Test"]
    ]
    CGImageDestinationAddImage(destination, image, properties as CFDictionary)
    try #require(CGImageDestinationFinalize(destination))
    return data as Data
}
