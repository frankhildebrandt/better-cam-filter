import CoreImage
import CoreMedia

/// CaptureEngine owns this processor and calls it only on its serial frame queue.
final class FrameProcessor {
    let context = CIContext(options: [.cacheIntermediates: false])
    private lazy var segmentation = SegmentationWorker(context: context)
    private let gestureReactions = GestureReactionProcessor()
    private var pool: CVPixelBufferPool?
    private var inputSize = CGSize.zero
    var outputConfiguration = OutputConfiguration() {
        didSet {
            guard outputConfiguration != oldValue else { return }
            pool = nil
            resetSegmentation()
            resetGestures()
        }
    }
    var background: CIImage? {
        didSet {
            if (oldValue == nil) != (background == nil) { resetSegmentation() }
        }
    }
    var segmentationConfiguration = SegmentationConfiguration() {
        didSet {
            if segmentationConfiguration != oldValue { segmentation.reset(configuration: segmentationConfiguration) }
        }
    }
    var keepMask: CIImage?
    private(set) var previewMask: CIImage?
    var gestureConfiguration: GestureConfiguration {
        get { gestureReactions.configuration }
        set { gestureReactions.configuration = newValue }
    }
    var detectedGesture: GestureKind? { gestureReactions.detectedGesture }
    var gestureError: String? { gestureReactions.error ?? reactionMaskError }
    private var reactionMaskError: String?

    func resetSegmentation() {
        segmentation.reset(frameRate: outputConfiguration.frameRate)
        previewMask = nil
    }

    func resetGestures() {
        gestureReactions.reset()
        reactionMaskError = nil
    }

    func previewReaction(_ reaction: ReactionKind, for gesture: GestureKind, at time: Double) {
        gestureReactions.preview(reaction, for: gesture, at: time)
    }

    func process(_ input: CVPixelBuffer, at time: CMTime, keepPreviewMask: Bool) throws -> CMSampleBuffer {
        let size = CGSize(width: CVPixelBufferGetWidth(input), height: CVPixelBufferGetHeight(input))
        if size != inputSize {
            resetSegmentation()
            resetGestures()
            inputSize = size
        }
        if pool == nil { pool = try VideoBuffers.makePool(configuration: outputConfiguration) }
        guard let pool else { throw VideoError.allocation }
        let foreground = FrameComposition.aspectFill(CIImage(cvPixelBuffer: input), in: outputConfiguration.bounds)
        let reactions = gestureReactions.frame(for: foreground, at: time.seconds)
        let outputImage: CIImage
        var personMask: CIImage?
        reactionMaskError = nil
        if let background {
            let preserved = try mask(for: foreground, at: time.seconds)
            personMask = preserved
            previewMask = keepPreviewMask ? preserved : nil
            outputImage = FrameComposition.replaceBackground(foreground: foreground, background: background,
                                                             mask: preserved, backgroundReaction: reactions.background)
        } else {
            previewMask = nil
            outputImage = foreground
        }
        if reactions.background != nil, personMask == nil {
            do {
                if let automatic = try segmentation.mask(for: foreground, at: time.seconds) {
                    personMask = FrameComposition.preserving(keepMask, in: automatic)
                }
            } catch {
                // Optional reaction masking must not interrupt an otherwise healthy camera stream.
                reactionMaskError = "Reaction-Hintergrund konnte nicht freigestellt werden: \(error.localizedDescription)"
            }
        }
        let composed = FrameComposition.compositeReactions(over: outputImage, foreground: reactions.foreground,
                                                           background: background == nil ? reactions.background : nil,
                                                           personMask: personMask)
        let buffer = try VideoBuffers.makePixelBuffer(from: pool)
        context.render(composed, to: buffer, bounds: outputConfiguration.bounds,
                       colorSpace: CGColorSpaceCreateDeviceRGB())
        return try VideoBuffers.makeSampleBuffer(buffer, at: time, duration: outputConfiguration.frameDuration)
    }

    private func mask(for image: CIImage, at time: Double) throws -> CIImage {
        // If neither analysis has a matte yet, keep the backdrop and explicit keep strokes visible.
        let automatic = try segmentation.mask(for: image, at: time) ?? CIImage(color: .black).cropped(to: image.extent)
        return FrameComposition.preserving(keepMask, in: automatic)
    }
}
