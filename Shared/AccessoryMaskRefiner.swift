import CoreImage

final class AccessoryMaskRefiner {
    private let context: CIContext
    private let temporal = AccessoryTemporalFilter()

    init(context: CIContext = CIContext(options: [.cacheIntermediates: false])) {
        self.context = context
    }

    func reset() { temporal.reset() }

    func refine(mask: CIImage, image: CIImage, time: Double = ProcessInfo.processInfo.systemUptime,
                detail: AccessoryDetail = .standard) -> CIImage {
        let extent = image.extent
        guard !extent.isEmpty, !extent.isInfinite, extent.width.isFinite, extent.height.isFinite else {
            reset()
            return mask
        }
        let width = max(1, Int(min(CGFloat(detail.rawValue), extent.width.rounded())))
        guard let frame = sample(image, mask: mask, width: width) else {
            reset()
            return mask
        }
        var evidence = frame.proposal().evidence
        if width > AccessoryDetail.standard.rawValue,
           let coarse = sample(image, mask: mask, width: AccessoryDetail.standard.rawValue) {
            // At finer scales gray metal can merge with the room through a few edge pixels.
            // Recover the material confirmed at the standard scale before updating history.
            AccessoryRegions.restoreMetal(from: coarse, in: frame, evidence: &evidence)
        }
        let stable = temporal.filter(evidence, person: frame.alpha, rgba: frame.rgba,
                                     width: width, height: frame.height, time: time)
        guard stable.contains(where: { $0 != 0 }) else { return mask }
        let small = CIImage(bitmapData: Data(stable), bytesPerRow: width,
                            size: CGSize(width: width, height: frame.height), format: .L8, colorSpace: nil)
        return FrameComposition.preserving(EdgeAwareMaskUpsampler.upsample(small, guide: image), in: mask)
    }

    private func sample(_ image: CIImage, mask: CIImage, width: Int) -> AccessorySamples? {
        let scaledHeight = CGFloat(width) * image.extent.height / image.extent.width
        // The region distance map stores pixel indices as Int32.
        guard let rows = Int(exactly: scaledHeight.rounded(.towardZero)), rows <= Int(Int32.max) / width else { return nil }
        let height = max(1, rows)
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        var alpha = [UInt8](repeating: 0, count: width * height)
        context.render(FrameComposition.alignMask(mask, to: bounds), toBitmap: &alpha, rowBytes: width,
                       bounds: bounds, format: .L8, colorSpace: nil)
        // Without a person anchor both proposal and temporal filtering would be empty.
        guard alpha.contains(where: { $0 > 200 }) else { return nil }
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        context.render(FrameComposition.alignMask(image, to: bounds), toBitmap: &rgba, rowBytes: width * 4,
                       bounds: bounds, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
        return AccessorySamples(rgba: rgba, alpha: alpha, width: width, height: height)
    }
}
