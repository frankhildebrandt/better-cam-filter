import CoreImage

enum RoomLearningTarget: Sendable {
    case emptyRoom, view
}

enum RoomLearningUpdate: Sendable {
    case countdown(Int)
    case progress(Double)
    case reference(RoomReference?)
    case view(RoomFingerprint?)
    case failed(String)
    case interrupted
}

/// Collect independent samples from the analysis queue. Nothing here changes the outgoing mask.
final class RoomCalibration {
    private static let interval = 1.0 / 8
    private let context = CIContext(options: [.cacheIntermediates: false])
    private let target: RoomLearningTarget
    private var emptyRoom = RoomReferenceLearning()
    private var view = RoomFingerprintLearning()
    private var count = 0
    private var nextTime: Double?
    let report: @Sendable (RoomLearningUpdate) -> Void

    init(target: RoomLearningTarget, report: @escaping @Sendable (RoomLearningUpdate) -> Void) {
        self.target = target
        self.report = report
    }

    /// Only evaluate the supplementary Vision request when a sample is due and the active provider needs it.
    func observe(_ image: CIImage, at time: Double, person: @autoclosure () -> CIImage?) -> Bool {
        guard time.isFinite, time >= (nextTime ?? time) else { return false }
        guard let mask = person() else { report(.interrupted); return true }
        let frame = AccessorySamples.render(context, image: image, mask: mask, width: AccessoryDetail.standard.rawValue)
        let sampleCount = target == .emptyRoom ? 12 : 24
        switch target {
        case .emptyRoom: emptyRoom.observe(frame)
        case .view: view.observe(frame)
        }
        count += 1
        if count == sampleCount {
            switch target {
            case .emptyRoom: report(.reference(emptyRoom.reference()))
            case .view: report(.view(view.fingerprint()))
            }
            return true
        }
        nextTime = max((nextTime ?? time) + Self.interval, time + Self.interval / 2)
        report(.progress(Double(count) / Double(sampleCount)))
        return false
    }
}
