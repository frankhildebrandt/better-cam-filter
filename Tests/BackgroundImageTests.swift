import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import BackgroundKit

struct BackgroundImageTests {
    @Test func rotatesImportedJPEGAndStoresUprightPixels() async throws {
        let url = temporaryFile()
        defer { try? FileManager.default.removeItem(at: url) }
        try sample(.jpeg, orientation: .right).write(to: url)
        let imported = try await BackgroundImage.read(url)
        #expect(imported.image.width == 8)
        #expect(imported.image.height == 16)

        let source = try #require(CGImageSourceCreateWithData(imported.png as CFData, nil))
        #expect(CGImageSourceGetType(source) as String? == UTType.png.identifier)
        try imported.png.write(to: url)
        let loaded = try await BackgroundImage.load(url)
        #expect(loaded.width == 8)
        #expect(loaded.height == 16)
    }

    @Test func uprightGeneratedPNGIsNotReencoded() async throws {
        let data = try sample(.png)
        let result = try await BackgroundImage.decode(data)
        #expect(result.png == data)
        #expect(result.image.width == 16)
        #expect(result.image.height == 8)
    }

    @Test func rejectsUnreadableInputAndHonorsCancellation() async throws {
        await #expect(throws: BackgroundError.self) { try await BackgroundImage.decode(Data([1, 2, 3])) }
        await #expect(throws: BackgroundError.self) { try await BackgroundImage.load(temporaryFile()) }
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await BackgroundImage.decode(Data())
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    private func temporaryFile() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    private func sample(_ format: UTType, orientation: CGImagePropertyOrientation = .up) throws -> Data {
        let context = try #require(CGContext(data: nil, width: 16, height: 8, bitsPerComponent: 8, bytesPerRow: 0,
                                           space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        let image = try #require(context.makeImage())
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, format.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, [kCGImagePropertyOrientation: orientation.rawValue] as CFDictionary)
        try #require(CGImageDestinationFinalize(destination))
        return data as Data
    }
}
