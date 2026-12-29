import CoreImage
import Vision

/// Detailed segmentation runs independently of the capture queue, which aligns its result to the live image.
final class SegmentationWorker: @unchecked Sendable {
    private let queue = DispatchQueue(label: "de.bettercam.segmentation", qos: .userInitiated)
    private let context: CIContext
    private let segmenter: ForegroundSegmenter
    // The live request and its settings are confined to the capture queue.
    private var configuration = SegmentationConfiguration()
    private var frameRate: Int32 = 30
    private lazy var livePerson = makeLivePersonRequest()
    private let lock = NSLock()
    private var generation: UInt64 = 0
    private var busy = false
    private struct Snapshot {
        let mask: CIImage
        let reference: CIImage
        let sourceTime: Double
    }
    private var latest: Result<Snapshot, Error>?
    private var completedAt = -Double.infinity

    init(context: CIContext) {
        self.context = context
        segmenter = ForegroundSegmenter(context: context)
    }

    // Called on the capture queue. An in-flight request may finish after invalidation.
    func reset(configuration: SegmentationConfiguration? = nil, frameRate: Int32? = nil) {
        if let configuration { self.configuration = configuration }
        if let frameRate { self.frameRate = frameRate }
        livePerson = makeLivePersonRequest()
        lock.withLock {
            generation &+= 1
            latest = nil
        }
        queue.async {
            if let configuration { self.segmenter.configuration = configuration }
            else { self.segmenter.reset() }
        }
    }

    func mask(for image: CIImage, at time: Double) throws -> CIImage? {
        let (snapshot, token) = lock.withLock {
            let snapshot = ProcessInfo.processInfo.systemUptime - completedAt <= 0.5 ? latest : nil
            guard !busy else { return (snapshot, nil as UInt64?) }
            busy = true
            return (snapshot, Optional(generation))
        }
        if let token {
            queue.async {
                let result = autoreleasepool {
                    Result {
                        let mask = try self.segmenter.mask(for: image, time: time)
                        let reference = try self.renderReference(image)
                        return Snapshot(mask: try Self.renderMask(mask, context: self.context),
                                        reference: reference, sourceTime: time)
                    }
                }
                if case .failure = result { self.segmenter.reset() }
                self.lock.withLock {
                    if token == self.generation {
                        self.latest = result
                        self.completedAt = ProcessInfo.processInfo.systemUptime
                    }
                    self.busy = false
                }
            }
        }
        let detail = try snapshot?.get()
        if configuration.provider == .apple, !configuration.maskSettings.enabled,
           let person = try? currentPerson(in: image) {
            guard let snapshot = detail, time >= snapshot.sourceTime,
                  time - snapshot.sourceTime <= 0.5 else { return person }
            return MaskMotionCompensator.updatePerson(mask: snapshot.mask, reference: snapshot.reference,
                                                      current: image, livePerson: person)
        }
        guard let snapshot = detail, time >= snapshot.sourceTime else { return nil }
        return MaskMotionCompensator.align(mask: snapshot.mask, reference: snapshot.reference, current: image)
    }

    private func makeLivePersonRequest() -> VNGeneratePersonSegmentationRequest {
        var settings = configuration.appleSettings
        if frameRate > 30 { settings.quality = .fast }
        else if settings.quality == .accurate { settings.quality = .balanced }
        return ForegroundSegmenter.makeRequest(settings: settings)
    }

    private func currentPerson(in image: CIImage) throws -> CIImage {
        let width = configuration.appleSettings.sanitized.analysisWidth
        let small = MaskMotionCompensator.analysisImage(image, maximumDimension: width > 0 ? min(512, width) : 512)
        try VNImageRequestHandler(ciImage: small, orientation: .up).perform([livePerson])
        guard let pixels = livePerson.results?.first?.pixelBuffer else { throw VideoError.segmentation }
        return FrameComposition.alignMask(CIImage(cvPixelBuffer: pixels), to: image.extent)
    }

    private func renderReference(_ image: CIImage) throws -> CIImage {
        let small = MaskMotionCompensator.analysisImage(image)
        guard let pixels = context.createCGImage(small, from: small.extent, format: .RGBA8,
                                                 colorSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                                 deferred: false) else { throw VideoError.allocation }
        return CIImage(cgImage: pixels)
    }

    /// Materialize the filter graph once, preserving linear mask weights and releasing its camera frame.
    static func renderMask(_ mask: CIImage, context: CIContext) throws -> CIImage {
        guard let gray = CGColorSpace(name: CGColorSpace.linearGray),
              let pixels = context.createCGImage(mask, from: mask.extent, format: .L8,
                                                 colorSpace: gray, deferred: false) else { throw VideoError.allocation }
        return CIImage(cgImage: pixels, options: [.colorSpace: NSNull()])
    }
}
