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
        let extent = image.extent
        guard !extent.isEmpty, !extent.isInfinite, extent.width.isFinite, extent.height.isFinite else {
            reset()
            return mask
        }
        let width = max(1, Int(min(CGFloat(detail.rawValue), extent.width.rounded())))
        let samplingMask = sampleMask ?? mask
        let frame = AccessorySamples.render(context, image: image, mask: samplingMask, width: width, requirePerson: true)
        guard !frame.alpha.isEmpty else {
            reset()
            return mask
        }
        var evidence = frame.proposal().evidence
        if width > AccessoryDetail.standard.rawValue {
            // At finer scales gray metal can merge with the room through a few edge pixels.
            // Recover the material confirmed at the standard scale before updating history.
            let coarse = AccessorySamples.render(context, image: image, mask: samplingMask,
                                                 width: AccessoryDetail.standard.rawValue, requirePerson: true)
            AccessoryRegions.restoreMetal(from: coarse, in: frame, evidence: &evidence)
        }
        let stable = temporal.filter(evidence, person: frame.alpha, rgba: frame.rgba,
                                     width: width, height: frame.height, time: time)
        return frame.preserving(stable, in: mask, guide: image)
    }
}

extension AccessorySamples {
    /// Read the color and native person mask on the same grid for detection, learning and playback.
    /// Only accessory detection requires a person. Calibration must also read an empty room.
    static func render(_ context: CIContext, image: CIImage, mask: CIImage, width: Int, requirePerson: Bool = false) -> Self {
        let empty = Self(rgba: [], alpha: [], width: 0, height: 0)
        let extent = image.extent
        guard width > 0, !extent.isEmpty, !extent.isInfinite else { return empty }
        let scaledHeight = CGFloat(width) * extent.height / extent.width
        guard let rows = Int(exactly: scaledHeight.rounded(.towardZero)) else { return empty }
        let height = max(1, rows)
        guard height <= Int(Int32.max) / width else { return empty }
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        var alpha = [UInt8](repeating: 0, count: width * height)
        context.render(FrameComposition.alignMask(mask, to: bounds), toBitmap: &alpha, rowBytes: width,
                       bounds: bounds, format: .L8, colorSpace: nil)
        guard !requirePerson || alpha.contains(where: { $0 > 200 }) else { return empty }
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        context.render(FrameComposition.alignMask(image, to: bounds), toBitmap: &rgba, rowBytes: width * 4,
                       bounds: bounds, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
        return AccessorySamples(rgba: rgba, alpha: alpha, width: width, height: height)
    }

    func preserving(_ pixels: [UInt8], in mask: CIImage, guide: CIImage) -> CIImage {
        guard pixels.contains(where: { $0 != 0 }) else { return mask }
        let small = CIImage(bitmapData: Data(pixels), bytesPerRow: width,
                            size: CGSize(width: width, height: height), format: .L8, colorSpace: nil)
        return FrameComposition.preserving(EdgeAwareMaskUpsampler.upsample(small, guide: guide), in: mask)
    }
}
