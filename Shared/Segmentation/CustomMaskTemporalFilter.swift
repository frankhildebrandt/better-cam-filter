import CoreImage

/// Bridge brief confidence losses only where the camera still sees the same foreground appearance.
final class CustomMaskTemporalFilter {
    private let context: CIContext
    private var retained = [UInt8]()
    private var colors = [UInt8]()
    private var difference = RoomDifference()
    private var lastConfidentTime = [Double]()
    private var sourceExtent = CGRect.null
    private var maskExtent = CGRect.null
    private var lastTime: Double?
    private var lastStrength = 0.0

    init(context: CIContext = CIContext(options: [.cacheIntermediates: false])) {
        self.context = context
    }

    func reset() {
        retained = []
        colors = []
        difference = RoomDifference()
        lastConfidentTime = []
        sourceExtent = .null
        maskExtent = .null
        lastTime = nil
        lastStrength = 0
    }

    func filter(mask: CIImage, image: CIImage, time: Double, strength: Double) -> CIImage {
        guard strength.isFinite, strength > 0, time.isFinite,
              image.extent.width.isFinite, image.extent.height.isFinite,
              image.extent.width > 0, image.extent.height > 0,
              !mask.extent.isInfinite, !mask.extent.isEmpty else { reset(); return mask }
        let width = max(1, min(320, Int(image.extent.width.rounded())))
        let frame = AccessorySamples.render(context, image: image, mask: mask, width: width)
        let held = stabilize(frame, image: image, mask: mask, time: time, amount: min(1, strength))
        guard held.contains(where: { $0 != 0 }) else { return mask }
        let additions = CIImage(bitmapData: Data(held), bytesPerRow: width,
                                size: CGSize(width: width, height: frame.height), format: .L8, colorSpace: nil)
        return FrameComposition.preserving(additions, in: mask)
    }

    /// Use the same native Vision sample for person continuity and moving foreground objects.
    func filterPerson(_ mask: CIImage, frame: AccessorySamples, image: CIImage, time: Double,
                      reference: RoomReference?, learner: RoomLearner? = nil, canLearn: Bool = true) -> CIImage {
        var held = stabilize(frame, image: image, mask: mask, time: time, amount: 1)
        if let reference {
            let additions = difference.mask(in: frame, reference: reference, time: time,
                                            learner: learner, held: held, canLearn: canLearn)
            for pixel in additions.indices where additions[pixel] != 0 { held[pixel] = 255 }
        }
        return frame.preserving(held, in: mask, guide: image)
    }

    private func stabilize(_ frame: AccessorySamples, image: CIImage, mask: CIImage,
                           time: Double, amount: Double) -> [UInt8] {
        let alpha = frame.alpha, rgba = frame.rgba
        let count = alpha.count
        let discontinuity = lastTime.map { time < $0 || time - $0 > 0.3 } ?? false
        if retained.count != count || sourceExtent != image.extent || maskExtent != mask.extent
            || lastStrength != amount || discontinuity {
            reset()
            retained = [UInt8](repeating: 0, count: count)
            lastConfidentTime = [Double](repeating: 0, count: count)
            colors = [UInt8](repeating: 0, count: count * 4)
        }
        sourceExtent = image.extent
        maskExtent = mask.extent
        lastTime = time
        lastStrength = amount
        var held = [UInt8](repeating: 0, count: count)
        for pixel in alpha.indices {
            if alpha[pixel] >= 224 {
                retained[pixel] = alpha[pixel]
                lastConfidentTime[pixel] = time
                for channel in 0..<3 { colors[pixel * 4 + channel] = rgba[pixel * 4 + channel] }
            } else if retained[pixel] > 0 {
                let sameAppearance = (0..<3).allSatisfy {
                    abs(Int(colors[pixel * 4 + $0]) - Int(rgba[pixel * 4 + $0])) <= 24
                }
                if sameAppearance && time - lastConfidentTime[pixel] < 0.12 * amount {
                    held[pixel] = retained[pixel]
                } else { retained[pixel] = 0 }
            }
        }
        return held
    }
}
