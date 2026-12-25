import CoreImage
import CoreVideo
import Testing
@testable import BetterCamCore

struct StagePictureTests {
    private let context = CIContext(options: [.cacheIntermediates: false])

    /// Red, green and blue at a point counted from the upper left corner.
    private func render(_ image: CIImage) throws -> (Int, Int) -> [UInt8] {
        let width = Int(StagePicture.bounds.width), height = Int(StagePicture.bounds.height)
        let buffer = try VideoBuffers.makePixelBuffer(from: VideoBuffers.makePool(width: width, height: height))
        context.render(image, to: buffer, bounds: StagePicture.bounds, colorSpace: StagePicture.colorSpace)
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        let row = CVPixelBufferGetBytesPerRow(buffer)
        let bytes = [UInt8](UnsafeRawBufferPointer(start: CVPixelBufferGetBaseAddress(buffer), count: row * height))
        return { x, y in [2, 1, 0].map { bytes[y * row + 4 * x + $0] } }
    }

    private func mask(_ value: UInt8, width: Int = 64, height: Int = 36) -> CIImage {
        CIImage(bitmapData: Data(repeating: value, count: width * height), bytesPerRow: width,
                size: CGSize(width: width, height: height), format: .L8, colorSpace: nil)
    }

    @Test(arguments: OutputResolution.allCases)
    func colorsStandAboveTheirOpacityInEveryFormat(resolution: OutputResolution) throws {
        let bounds = OutputConfiguration(resolution: resolution).bounds
        let point = try render(StagePicture.pack(CIImage(color: .red).cropped(to: bounds), mask: mask(255)))
        #expect(point(960, 540)[0] > 240 && point(960, 540)[1] < 15)
        #expect(point(960, 1620).allSatisfy { $0 > 250 })
    }

    /// The stage reads the opacity as a number. A color conversion would make every soft edge too wide or too narrow.
    @Test(arguments: [0, 64, 128, 191, 255] as [UInt8])
    func theOpacityIsNotConvertedLikeAColor(value: UInt8) throws {
        let foreground = CIImage(color: .blue).cropped(to: StagePicture.half)
        let point = try render(StagePicture.pack(foreground, mask: mask(value)))
        for channel in point(960, 1620) { #expect(abs(Int(channel) - Int(value)) <= 2) }
    }

    @Test func theMaskKeepsItsPlace() throws {
        let left = mask(255).cropped(to: CGRect(x: 0, y: 0, width: 32, height: 36))
            .composited(over: mask(0))
        let point = try render(StagePicture.pack(CIImage(color: .green).cropped(to: StagePicture.half), mask: left))
        #expect(point(480, 1620)[0] > 250 && point(1440, 1620)[0] < 5)
    }
}
