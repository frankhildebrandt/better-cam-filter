import CoreImage
import Vision

/// Raw model output for one frame, before refinement. Masks cover the analyzed image's extent.
struct SegmentationAnalysis {
    let primary: CIImage
    /// Vision's person mask, when a non-person provider should be supported by it.
    let supportingPerson: CIImage?
    /// Native Vision samples for accessory detection, before edge-aware upsampling.
    let rawPerson: CIImage?
}

/// Runs Vision or Core ML on a frame. Vision requests are stateful and must stay on one serial queue.
final class SegmentationAnalyzer {
    var configuration = SegmentationConfiguration() {
        didSet {
            if configuration.provider != .custom || configuration.customModelURL != oldValue.customModelURL
                || configuration.inferenceSettings != oldValue.inferenceSettings { custom = nil }
            reset()
        }
    }
    private var person = SegmentationAnalyzer.makeRequest()
    private let objects = VNGenerateForegroundInstanceMaskRequest()
    private var custom: CustomForegroundSegmenter?

    /// Start a new video sequence; Vision smooths person masks across frames of one request.
    func reset() {
        person = Self.makeRequest(settings: configuration.appleSettings)
    }

    static func makeRequest(settings: AppleRecognitionSettings = .init()) -> VNGeneratePersonSegmentationRequest {
        let request = VNGeneratePersonSegmentationRequest()
        switch settings.quality {
        case .fast: request.qualityLevel = .fast
        case .balanced: request.qualityLevel = .balanced
        case .accurate: request.qualityLevel = .accurate
        }
        if VNGeneratePersonSegmentationRequest.supportedRevisions.contains(settings.revision) {
            request.revision = settings.revision
        }
        request.preferBackgroundProcessing = settings.preferBackgroundProcessing
        request.outputPixelFormat = kCVPixelFormatType_OneComponent8
        return request
    }

    /// Analyze the already cropped camera image; masks map back to its full extent without a second crop.
    /// Vision requests share one handler so the analysis image is prepared only once per frame.
    func analyze(_ image: CIImage) throws -> SegmentationAnalysis {
        lazy var handler = analysisHandler(for: image)
        let primary: CIImage
        switch configuration.provider {
        case .custom:
            guard let url = configuration.customModelURL else { throw CustomSegmentationError.missingModel }
            if custom == nil { custom = try CustomForegroundSegmenter(modelURL: url, settings: configuration.inferenceSettings) }
            guard let custom else { throw CustomSegmentationError.missingModel }
            primary = try custom.mask(for: image)
        case .apple:
            let raw = try personMask(using: handler)
            return SegmentationAnalysis(primary: EdgeAwareMaskUpsampler.upsample(raw, guide: image),
                                        supportingPerson: nil, rawPerson: raw)
        case .appleObjects: primary = try objectMask(for: image, using: handler)
        }
        let settings = configuration.maskSettings
        let raw = settings.enabled && settings.personSupport ? try personMask(using: handler) : nil
        return SegmentationAnalysis(primary: primary, supportingPerson: raw.map {
            EdgeAwareMaskUpsampler.upsample($0, guide: image)
        }, rawPerson: raw)
    }

    /// Supply a training sample when the active model has no person output of its own.
    func samplePerson(_ image: CIImage) throws -> CIImage {
        try personMask(using: analysisHandler(for: image))
    }

    private func analysisHandler(for image: CIImage) -> VNImageRequestHandler {
        let width = configuration.appleSettings.sanitized.analysisWidth
        let scale = width == 0 ? 1 : min(1, CGFloat(width) / image.extent.width)
        let analysis = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        return VNImageRequestHandler(ciImage: analysis, orientation: .up)
    }

    private func personMask(using handler: VNImageRequestHandler) throws -> CIImage {
        try handler.perform([person])
        guard let result = person.results?.first else { throw VideoError.segmentation }
        return CIImage(cvPixelBuffer: result.pixelBuffer)
    }

    private func objectMask(for image: CIImage, using handler: VNImageRequestHandler) throws -> CIImage {
        objects.preferBackgroundProcessing = configuration.appleSettings.preferBackgroundProcessing
        try handler.perform([objects])
        guard let result = objects.results?.first, !result.allInstances.isEmpty else {
            return CIImage(color: .black).cropped(to: image.extent)
        }
        let pixels = try result.generateScaledMaskForImage(forInstances: result.allInstances, from: handler)
        return EdgeAwareMaskUpsampler.upsample(CIImage(cvPixelBuffer: pixels, options: [.colorSpace: NSNull()]), guide: image)
    }
}
