import CoreImage
import CoreMedia
import Foundation

/// One camera frame with its raw segmentation, handed from the analysis queue to the composition queue.
/// Nothing in it is mutated after the hand-over.
struct AnalyzedFrame: @unchecked Sendable {
    let input: CVPixelBuffer
    let time: CMTime
    /// The camera image aspect-filled to the output bounds.
    let foreground: CIImage
    /// Nil when no stage needed a mask for this frame.
    let segmentation: Result<SegmentationAnalysis, any Error>?
    var privacy: CameraPrivacy = .off
    var quality: CaptureQuality = .full
    var privacyRevision: UInt64 = 0
}

/// Throttles camera frames to the output rate and runs Vision or Core ML on them.
/// CaptureEngine confines it to its analysis queue, so the next frame's analysis overlaps composition.
final class FrameAnalysisStage {
    var outputConfiguration = OutputConfiguration() {
        didSet { if outputConfiguration != oldValue { reset() } }
    }
    var segmentationConfiguration = SegmentationConfiguration() {
        didSet { updateAnalyzer() }
    }
    var quality: CaptureQuality = .full {
        didSet {
            guard oldValue != quality else { return }
            updateAnalyzer()
            nextFrame = 0
        }
    }
    var privacyPolicy = PrivacyPolicy.off {
        didSet { if privacyPolicy != oldValue { presence.reset() } }
    }
    private let presence = PersonPresence()
    private var wasCovered = false

    private func updateAnalyzer() {
        let adjusted = quality.applying(to: segmentationConfiguration)
        if adjusted != analyzer.configuration { analyzer.configuration = adjusted }
    }
    /// A replacement background needs a mask for every frame.
    var backgroundEnabled = false {
        didSet { if backgroundEnabled != oldValue { analyzer.reset() } }
    }
    /// The HyprAvatar stage shows only the cut-out person.
    var stageEnabled = false {
        didSet { if stageEnabled != oldValue, !backgroundEnabled { analyzer.reset() } }
    }
    /// Rear gesture reactions need a person mask while they play.
    var reactionsNeedMask = false
    var calibration: RoomCalibration?
    private let analyzer = SegmentationAnalyzer()
    private var nextFrame: TimeInterval = 0
    private var inputSize = CGSize.zero

    func reset() {
        calibration?.report(.interrupted)
        calibration = nil
        analyzer.reset()
        presence.reset()
        wasCovered = false
        nextFrame = 0
        inputSize = .zero
    }

    /// Accept frames at the configured output rate; cameras may deliver faster.
    func admit(at now: TimeInterval) -> Bool {
        guard now + 0.001 >= nextFrame else { return false }
        let interval = 1.0 / Double(quality.frameRate(for: outputConfiguration))
        // Keep the cadence through small timing variations. After a stall, skip missed
        // slots so the very next camera callback cannot immediately trigger another analysis.
        let nextSlot = nextFrame + interval
        nextFrame = nextFrame == 0 || nextSlot <= now ? now + interval : nextSlot
        return true
    }

    /// Crop the frame to the output and segment it when a mask is needed. Failures restart Vision's sequence.
    func analyze(_ input: CVPixelBuffer, at time: CMTime) -> AnalyzedFrame {
        let size = CGSize(width: CVPixelBufferGetWidth(input), height: CVPixelBufferGetHeight(input))
        if size != inputSize {
            analyzer.reset()
            presence.reset()
            inputSize = size
        }
        let foreground = FrameComposition.aspectFill(CIImage(cvPixelBuffer: input), in: outputConfiguration.bounds)
        let privacy = privacyPolicy.delay.map { presence.check(foreground, at: time.seconds, delay: $0) } ?? .off
        if wasCovered != privacy.coversCamera {
            analyzer.reset()
            wasCovered = privacy.coversCamera
        }
        let needsMask = backgroundEnabled || stageEnabled || reactionsNeedMask
        let segmentation = needsMask && !privacy.coversCamera ? Result { try analyzer.analyze(foreground) } : nil
        // A user-requested empty-room calibration also needs samples while the away picture is on.
        if let calibration, backgroundEnabled {
            let raw = try? segmentation?.get().rawPerson
            if calibration.observe(foreground, at: time.seconds, person: raw ?? (try? analyzer.samplePerson(foreground))) {
                self.calibration = nil
            }
        }
        if case .failure = segmentation { analyzer.reset() }
        return AnalyzedFrame(input: input, time: time, foreground: foreground, segmentation: segmentation,
                             privacy: privacy, quality: quality, privacyRevision: privacyPolicy.revision)
    }
}
