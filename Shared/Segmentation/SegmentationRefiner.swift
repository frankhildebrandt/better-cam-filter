import CoreImage
import Foundation

/// Turns raw masks into the final foreground mask: person support, accessories, thresholds and temporal filtering.
/// Keeps per-pixel history and must stay on one serial queue.
final class SegmentationRefiner {
    var configuration = SegmentationConfiguration() { didSet { reset() } }
    var roomMode = RoomMode.manual(nil) { didSet { reset() } }
    private var recognition = RoomRecognition()
    var detection: RoomDetection { recognition.status }
    private var learners: [UUID: RoomLearner] = [:]
    private var activeLearner: RoomLearner?
    private var learningProtection = [UInt8]()
    var learningReport: RoomLearningReport? { activeLearner?.report }
    private let context: CIContext
    private let maskRefiner = CustomMaskRefiner()
    private let maskTemporal: CustomMaskTemporalFilter
    private let accessories: AccessoryMaskRefiner

    init(context: CIContext = CIContext(options: [.cacheIntermediates: false])) {
        self.context = context
        maskTemporal = CustomMaskTemporalFilter(context: context)
        accessories = AccessoryMaskRefiner(context: context)
    }

    func reset() {
        activeLearner?.suspend()
        activeLearner = nil
        recognition = RoomRecognition()
        maskTemporal.reset()
        accessories.reset()
    }

    /// Preserve the most recent corrections when another profile becomes active between checkpoints.
    func configureLearning(_ setups: [UUID: RoomLearningSetup]) {
        var next = [UUID: RoomLearner]()
        for (id, setup) in setups {
            if let learner = learners[id], learner.key == setup.key {
                if learner.enabled != setup.enabled {
                    learner.enabled = setup.enabled
                    learner.suspend()
                }
                next[id] = learner
            } else {
                next[id] = RoomLearner(setup)
            }
        }
        learners = next
        if let activeLearner, !next.values.contains(where: { $0 === activeLearner }) {
            self.activeLearner = nil
        }
    }

    /// Rasterize the user's protected areas only when they change, off the live frame path.
    func setLearningProtection(_ mask: CIImage?) {
        guard let mask, !learners.isEmpty else { learningProtection = []; return }
        let width = RoomAdaptation.width, height = RoomAdaptation.height
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        var bytes = [UInt8](repeating: 0, count: width * height)
        context.render(FrameComposition.alignMask(mask, to: bounds), toBitmap: &bytes, rowBytes: width,
                       bounds: bounds, format: .L8, colorSpace: nil)
        learningProtection = bytes
    }

    /// Refine the analysis of `image`. A supporting person mask is used only when the analysis contains one,
    /// so a frame analyzed just before a configuration change still refines safely.
    func refine(_ analysis: SegmentationAnalysis, image: CIImage, time: Double, canLearn: Bool = true) -> CIImage {
        if roomMode.usesVision { return refineRoom(analysis, image: image, time: time, canLearn: canLearn) }
        let settings = configuration.maskSettings
        let detail = configuration.appleSettings.accessoryDetail
        var mask = analysis.primary
        if settings.enabled {
            if var person = analysis.supportingPerson {
                if settings.accessorySupport {
                    person = accessories.refine(mask: person, image: image, time: time, detail: detail,
                                                sampleMask: analysis.rawPerson)
                }
                mask = FrameComposition.preserving(person, in: mask)
            }
            mask = maskRefiner.refine(mask, settings: settings)
            mask = maskTemporal.filter(mask: mask, image: image, time: time, strength: settings.temporalStrength)
        }
        if configuration.provider == .apple && configuration.appleAccessories.isActive {
            mask = accessories.refine(mask: mask, image: image, time: time, detail: detail,
                                      sampleMask: settings.enabled ? nil : analysis.rawPerson)
        }
        return mask
    }

    /// Recognition and refinement share one readback of this frame and its native person mask.
    private func refineRoom(_ analysis: SegmentationAnalysis, image: CIImage, time: Double, canLearn: Bool) -> CIImage {
        guard let raw = analysis.rawPerson, time.isFinite, !image.extent.isEmpty, !image.extent.isInfinite
        else { reset(); return analysis.primary }
        let frame = AccessorySamples.render(context, image: image, mask: raw, width: roomMode.sampleWidth)
        let selected: RoomProfile?
        let confirmed: Bool
        switch roomMode {
        case .manual(let profile):
            selected = profile
            confirmed = true
        case .automatic(let profiles):
            let old = detection.profileID
            recognition.observe(frame, time: time, profiles: profiles)
            if detection.profileID != old {
                maskTemporal.reset()
                accessories.reset()
            }
            selected = recognition.active
            confirmed = recognition.confirmedForLearning
        }
        let learner = selected.flatMap { learners[$0.id] }
        if activeLearner !== learner {
            activeLearner?.suspend()
            activeLearner?.protectedPixels = []
            activeLearner = learner
        }
        learner?.protectedPixels = learningProtection
        if selected?.needsReference == true {
            return accessories.refine(mask: analysis.primary, image: image, time: time, sampleMask: raw)
        }
        return maskTemporal.filterPerson(analysis.primary, frame: frame, image: image, time: time,
                                         reference: selected?.reference, learner: learner, canLearn: canLearn && confirmed)
    }
}
