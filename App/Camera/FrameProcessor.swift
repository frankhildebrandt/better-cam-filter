import CoreImage
import CoreMedia
import Foundation

/// Refines masks and composes analyzed frames.
/// CaptureEngine owns this processor and calls it only on its serial composition queue.
final class FrameProcessor {
    let context = CIContext(options: [.cacheIntermediates: false])
    private let outputColorSpace = CGColorSpaceCreateDeviceRGB()
    private lazy var refiner = SegmentationRefiner(context: context)
    private let gestureReactions = GestureReactionProcessor()
    private lazy var awayPicture = AwayPicture.make()
    var privacyPolicy = PrivacyPolicy.off
    private(set) var privacy: CameraPrivacy = .off
    /// Never used for CMIO, HyprAvatar or the main camera preview.
    private(set) var gesturePreview: CIImage?
    var rehearsing: Bool {
        get { gestureReactions.rehearsing }
        set { gestureReactions.rehearsing = newValue }
    }
    private var quality: CaptureQuality = .full
    private var pool: CVPixelBufferPool?
    private var inputSize: CGSize?
    var outputConfiguration = OutputConfiguration() {
        didSet {
            guard outputConfiguration != oldValue else { return }
            pool = nil
            resetSegmentation()
            resetGestures()
        }
    }
    /// Changing only the virtual backdrop leaves the real camera view and its recognition unchanged.
    var background: CIImage? {
        didSet {
            if case .automatic = roomMode, oldValue != nil, background != nil { return }
            resetSegmentation()
        }
    }
    var segmentationConfiguration = SegmentationConfiguration() {
        didSet {
            if segmentationConfiguration != oldValue {
                refiner.configuration = quality.applying(to: segmentationConfiguration)
            }
        }
    }
    var roomMode: RoomMode {
        get { refiner.roomMode }
        set { if newValue != refiner.roomMode { refiner.roomMode = newValue } }
    }
    var roomDetection: RoomDetection { refiner.detection }
    var learningReport: RoomLearningReport? { refiner.learningReport }
    var learningSuspended = false
    func configureLearning(_ setups: [UUID: RoomLearningSetup]) { refiner.configureLearning(setups) }
    var keepMask: CIImage? {
        didSet { refiner.setLearningProtection(keepMask) }
    }
    /// The HyprAvatar stage needs a mask for every frame, also without a replacement background.
    var stageEnabled = false
    /// The refined mask of the last frame, if one was needed and available.
    private(set) var personMask: CIImage?
    /// Stage and gesture masks alone must never replace the normal camera preview.
    var backgroundMask: CIImage? { background == nil || privacy.coversCamera ? nil : personMask }
    /// Whether the last frame played a rear reaction, which the analysis stage must segment for.
    private(set) var reactionsNeedMask = false
    var gestureConfiguration: GestureConfiguration {
        get { gestureReactions.configuration }
        set { gestureReactions.configuration = newValue }
    }
    var detectedGesture: GestureKind? { gestureReactions.detectedGesture }
    var gestureError: String? { gestureReactions.error ?? reactionMaskError }
    private var reactionMaskError: String?

    func resetSegmentation() {
        if roomDetection.profileID != nil { keepMask = nil }
        refiner.reset()
        personMask = nil
    }

    func resetGestures() {
        inputSize = nil
        gestureReactions.reset()
        gesturePreview = nil
        reactionMaskError = nil
        reactionsNeedMask = false
    }

    func endGesturePreview() {
        gestureReactions.endPreview()
        gesturePreview = nil
    }

    func previewReaction(_ reaction: ReactionKind, for gesture: GestureKind, at time: Double) {
        gestureReactions.preview(reaction, for: gesture, at: time)
    }

    /// Compose one analyzed frame. Returns nil for a frame analyzed before the analysis stage learned
    /// about a replacement background, so the real room is never sent. A rear reaction that starts
    /// before its mask arrives is simply drawn a frame or two later.
    func process(_ frame: AnalyzedFrame) throws -> CMSampleBuffer? {
        let size = CGSize(width: CVPixelBufferGetWidth(frame.input), height: CVPixelBufferGetHeight(frame.input))
        if size != inputSize {
            resetSegmentation()
            // A preview can be requested before the first frame of a new session arrives.
            if inputSize != nil { resetGestures() }
            inputSize = size
        }
        if pool == nil { pool = try VideoBuffers.makePool(configuration: outputConfiguration) }
        guard let pool else { throw VideoError.allocation }
        let wasCovered = privacy.coversCamera
        privacy = privacyPolicy.resolve(frame.privacy, revision: frame.privacyRevision)
        gesturePreview = nil
        reactionMaskError = nil
        personMask = nil
        if privacy.coversCamera != wasCovered {
            resetSegmentation()
            resetGestures()
            inputSize = size
        }
        if privacy.coversCamera {
            // The stage gets fully transparent black, even if a keep region covers the entire image.
            if stageEnabled { personMask = CIImage(color: .black).cropped(to: outputConfiguration.bounds) }
            return try sample(FrameComposition.aspectFill(awayPicture, in: outputConfiguration.bounds), from: pool, at: frame.time)
        }
        if quality != frame.quality {
            quality = frame.quality
            refiner.configuration = quality.applying(to: segmentationConfiguration)
        }
        let foreground = frame.foreground
        let reactions = gestureReactions.frame(for: foreground, at: frame.time.seconds)
        reactionsNeedMask = reactions.live.background != nil || reactions.local?.background != nil
        if background != nil || stageEnabled || reactionsNeedMask {
            do { personMask = try mask(for: frame) }
            catch {
                resetSegmentation()
                if background != nil { throw error }
                // A failed optional mask must never interrupt the ordinary stream.
                reactionMaskError = "Person konnte nicht freigestellt werden: \(error.localizedDescription)"
            }
            if background != nil && personMask == nil { return nil }
        }
        let composed = compose(foreground, reactions: reactions.live)
        if let local = reactions.local { gesturePreview = compose(foreground, reactions: local) }
        return try sample(composed, from: pool, at: frame.time)
    }

    private func compose(_ foreground: CIImage, reactions: ReactionLayers) -> CIImage {
        var image = foreground
        if let background, let personMask {
            image = FrameComposition.replaceBackground(foreground: foreground, background: background,
                                                       mask: personMask, backgroundReaction: reactions.background)
        }
        return FrameComposition.compositeReactions(over: image, foreground: reactions.foreground,
                                                    background: background == nil ? reactions.background : nil,
                                                    personMask: personMask)
    }

    private func sample(_ composed: CIImage, from pool: CVPixelBufferPool, at time: CMTime) throws -> CMSampleBuffer {
        let buffer = try VideoBuffers.makePixelBuffer(from: pool)
        context.render(composed, to: buffer, bounds: outputConfiguration.bounds, colorSpace: outputColorSpace)
        return try VideoBuffers.makeSampleBuffer(buffer, at: time, duration: outputConfiguration.frameDuration)
    }

    /// Refine the frame's raw segmentation with the keep mask; nil when the frame was not segmented.
    private func mask(for frame: AnalyzedFrame) throws -> CIImage? {
        guard let segmentation = frame.segmentation else { return nil }
        let previous = roomDetection.profileID
        let automatic = refiner.refine(try segmentation.get(), image: frame.foreground, time: frame.time.seconds,
                                       canLearn: background != nil && !learningSuspended)
        if previous != roomDetection.profileID { keepMask = nil }
        return FrameComposition.preserving(keepMask, in: automatic)
    }
}
