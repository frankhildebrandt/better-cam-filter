import CoreImage

final class AccessoryMaskRefiner {
    private let context: CIContext
    private let temporal = AccessoryTemporalFilter()

    init(context: CIContext = CIContext(options: [.cacheIntermediates: false])) {
        self.context = context
    }

    func reset() { temporal.reset() }

    /// Read Vision's native mask when available so sampling never renders a full-resolution
    /// edge-aware filter at each detail level. The final union always uses the full mask.
    func refine(mask: CIImage, image: CIImage, time: Double = ProcessInfo.processInfo.systemUptime,
                detail: AccessoryDetail = .standard, sampleMask: CIImage? = nil) -> CIImage {
        let width = min(detail.rawValue, max(1, Int(image.extent.width.rounded())))
        let frame = AccessorySamples.render(context, image: image, mask: sampleMask ?? mask, width: width)
        var evidence = frame.proposal().evidence
        if width > AccessoryDetail.standard.rawValue {
            // At finer scales gray metal can merge with the room through a few edge pixels.
            // Recover the material confirmed at the standard scale before updating history.
            let coarse = AccessorySamples.render(context, image: image, mask: sampleMask ?? mask, width: AccessoryDetail.standard.rawValue)
            AccessoryRegions.restoreMetal(from: coarse, in: frame, evidence: &evidence)
        }
        let stable = temporal.filter(evidence, person: frame.alpha, rgba: frame.rgba,
                                     width: width, height: frame.height, time: time)
        return frame.preserving(stable, in: mask, guide: image)
    }
}

extension AccessorySamples {
    /// Read the color and native person mask on the same grid for detection, learning and playback.
    static func render(_ context: CIContext, image: CIImage, mask: CIImage, width: Int) -> Self {
        let height = max(1, Int(CGFloat(width) * image.extent.height / image.extent.width))
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        var alpha = [UInt8](repeating: 0, count: width * height)
        context.render(FrameComposition.alignMask(image, to: bounds), toBitmap: &rgba, rowBytes: width * 4,
                       bounds: bounds, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
        context.render(FrameComposition.alignMask(mask, to: bounds), toBitmap: &alpha, rowBytes: width,
                       bounds: bounds, format: .L8, colorSpace: nil)
        return AccessorySamples(rgba: rgba, alpha: alpha, width: width, height: height)
    }

    func preserving(_ pixels: [UInt8], in mask: CIImage, guide: CIImage) -> CIImage {
        guard pixels.contains(where: { $0 != 0 }) else { return mask }
        let small = CIImage(bitmapData: Data(pixels), bytesPerRow: width,
                            size: CGSize(width: width, height: height), format: .L8, colorSpace: nil)
        return FrameComposition.preserving(EdgeAwareMaskUpsampler.upsample(small, guide: guide), in: mask)
    }
}
