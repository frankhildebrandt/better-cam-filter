import CoreImage
import Foundation

/// Measure the accessory pass including readback and final mask rendering, without a live camera or Vision.
@main
enum BenchmarkAccessories {
    static func main() {
        let context = CIContext(options: [.cacheIntermediates: false])
        let bounds = CameraConfiguration.bounds
        let black = CIImage(color: .black).cropped(to: bounds)
        let white = CIImage(color: .white).cropped(to: bounds)
        let body = CGRect(x: 770, y: 0, width: 480, height: 920)
        let chair = CGRect(x: 1260, y: 0, width: 240, height: 780)
        let boom = CGRect(x: 0, y: 358, width: 710, height: 24)
        let microphone = CGRect(x: 660, y: 320, width: 100, height: 250)
        let person = white.cropped(to: body).composited(over: black)
        let small = FrameComposition.alignMask(person, to: CGRect(x: 0, y: 0, width: 384, height: 216))
        var output = [UInt8](repeating: 0, count: CameraConfiguration.width * CameraConfiguration.height)
        for detail in AccessoryDetail.allCases {
            let refiner = AccessoryMaskRefiner(context: context)
            var timings: [Double] = []
            for frame in 0..<70 {
                autoreleasepool {
                    let shift = CGFloat(frame % 12) * 2
                    let parts = [body, chair, boom.offsetBy(dx: 0, dy: shift), microphone.offsetBy(dx: 0, dy: shift)]
                    let image = parts.reduce(white) { black.cropped(to: $1).composited(over: $0) }
                    let mask = EdgeAwareMaskUpsampler.upsample(small, guide: image)
                    let start = ProcessInfo.processInfo.systemUptime
                    let result = refiner.refine(mask: mask, image: image, time: Double(frame) / 30, detail: detail, sampleMask: small)
                    context.render(result, toBitmap: &output, rowBytes: CameraConfiguration.width,
                                   bounds: bounds, format: .L8, colorSpace: nil)
                    if frame >= 10 { timings.append((ProcessInfo.processInfo.systemUptime - start) * 1000) }
                }
            }
            guard output[540 * 1920 + 1000] > 200, output[700 * 1920 + 1400] > 200,
                  output[690 * 1920 + 300] > 200, output[100 * 1920 + 100] < 32 else {
                print("Invalid mask output at \(detail.rawValue) px, check Core Image rendering.")
                exit(1)
            }
            timings.sort()
            print(String(format: "%d px, median %.2f ms, p95 %.2f ms", detail.rawValue, timings[30], timings[56]))
        }
    }
}
