import CoreImage
import CoreML
import Foundation

/// Local component benchmarks. No camera, model weights, network or personal images.
@main
enum BenchmarkMasks {
    static func main() throws {
        let mask = try MLMultiArray(shape: [1, 1, 320, 320], dataType: .float32)
        mask.withUnsafeMutableBytes { raw, _ in
            let values = raw.bindMemory(to: Float.self)
            for index in values.indices { values[index] = Float(index % 113) / 112 }
        }
        try measure("Float32 320×320 · decode", warmup: 20, count: 301) { _ in
            let image = try CustomMaskDecoder.image(from: mask)
            precondition(image.extent.size == CGSize(width: 320, height: 320))
        }

        let context = CIContext(options: [.cacheIntermediates: false])
        for scene in Scene.allCases {
            let (image, person) = scene.images()
            for detail in AccessoryDetail.allCases {
                let refiner = AccessoryMaskRefiner(context: context)
                measure("1080p · \(scene) · \(detail.rawValue) px", warmup: 5, count: 25) { frame in
                    let mask = refiner.refine(mask: person, image: image, time: Double(frame) / 30, detail: detail)
                    // Include rendering and readback, not just construction of a lazy CIImage.
                    var output = [UInt8](repeating: 0, count: 1920 * 1080)
                    context.render(mask, toBitmap: &output, rowBytes: 1920, bounds: image.extent,
                                   format: .L8, colorSpace: nil)
                    precondition(output[540 * 1920 + 960] == (scene == .absent ? 0 : 255))
                }
            }
        }
    }

    private static func measure(_ name: String, warmup: Int, count: Int, _ body: (Int) throws -> Void) rethrows {
        var times = [Double]()
        for frame in 0..<(warmup + count) {
            try autoreleasepool {
                let start = DispatchTime.now().uptimeNanoseconds
                try body(frame)
                let elapsed = DispatchTime.now().uptimeNanoseconds - start
                if frame >= warmup { times.append(Double(elapsed) / 1_000_000) }
            }
        }
        times.sort()
        print(name, String(format: "n=%d   p50 %.3f ms   p95 %.3f ms", count, times[count / 2], times[count * 95 / 100]))
    }

    private enum Scene: CaseIterable {
        case absent, plain, desk, textured

        func images() -> (CIImage, CIImage) {
            let width = 1920, height = 1080
            let size = CGSize(width: width, height: height)
            var rgba = [UInt8](repeating: 255, count: width * height * 4)
            var mask = [UInt8](repeating: 0, count: width * height)
            func paint(_ columns: Range<Int>, _ rows: Range<Int>, _ rgb: [UInt8], alpha: UInt8 = 0) {
                for row in rows {
                    for column in columns {
                        let pixel = row * width + column
                        mask[pixel] = alpha
                        for channel in 0..<3 { rgba[pixel * 4 + channel] = rgb[channel] }
                    }
                }
            }
            if self != .absent {
                paint(768..<1536, 135..<1079, [170, 170, 170], alpha: 255)
            }
            if self == .desk || self == .textured {
                // Dark clothing, chair, boom arm, plug, reflection and thin cable.
                paint(960..<1440, 432..<1079, [32, 38, 28], alpha: 255)
                paint(1538..<1728, 360..<945, [25, 28, 21])
                paint(480..<768, 810..<815, [19, 22, 18])
                paint(465..<480, 810..<815, [165, 165, 165])
                paint(468..<477, 811..<814, [239, 239, 239])
                paint(213..<465, 812..<813, [210, 30, 70])
            }
            if self == .textured {
                var seed: UInt64 = 1234567
                func next(_ limit: UInt64) -> UInt8 {
                    seed = seed &* 6364136223846793005 &+ 1442695040888963407
                    return UInt8((seed >> 29) % limit)
                }
                for pixel in mask.indices where next(100) < 15 {
                    for channel in 0..<3 { rgba[pixel * 4 + channel] = next(256) }
                }
            }
            let image = CIImage(bitmapData: Data(rgba), bytesPerRow: width * 4, size: size, format: .RGBA8,
                                colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
            let person = CIImage(bitmapData: Data(mask), bytesPerRow: width, size: size, format: .L8, colorSpace: nil)
            return (image, person)
        }
    }
}
