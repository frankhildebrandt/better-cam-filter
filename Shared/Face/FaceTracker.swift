import Foundation

/// The movements of a face that a figure can follow, as one line of JSON for HyprAvatar.
/// Angles are in degrees away from the usual posture: `yaw` grows towards the person's left, `pitch` downwards and
/// `roll` towards their right shoulder. `closed` and `smile` go from 0 to 1.
struct FaceMovement: Codable, Equatable, Sendable {
    var yaw, pitch, roll, closed, smile: Double

    var line: Data {
        get throws { try JSONEncoder().encode(self) + Data("\n".utf8) }
    }
}

/// Turns the trembling measures of a face into calm movements. The first moment shows how the person usually looks, so
/// a camera beside the screen does no harm.
struct FaceTracker {
    /// Measures that belong to the first moment, about a second.
    static let introduction = 30
    /// Lids that are open for a part of these seconds show how far the eyes usually open.
    private static let memory = 5.0
    /// A raised head also lifts the corners of the mouth by this much per degree.
    private static let liftPerDegree = 0.003
    /// A lowered head also lowers the lids by this share per degree, but never by more than half.
    private static let droopPerDegree = 0.03
    /// Lids that hang lower than this say nothing about how far the eyes usually open.
    private static let raised = 0.75
    private static let closed = 0.4

    private var seen: [FaceMeasure] = []
    private var usual: FaceMeasure?
    private var eyes: [(time: Double, value: Double)] = []
    private var openEyes = Double.ulpOfOne
    private var yaw = SteadyValue(), pitch = SteadyValue(), roll = SteadyValue(), smile = SteadyValue(speed: 0.5)

    /// Nil during the first moment.
    mutating func follow(_ measure: FaceMeasure, at time: Double) -> FaceMovement? {
        // A non-finite value would permanently poison the filter and make every JSON line fail.
        guard time.isFinite, measure.yaw.isFinite, measure.pitch.isFinite, measure.roll.isFinite,
              measure.eyes.isFinite, measure.eyes >= 0, measure.smile.isFinite else { return nil }
        let turned = measure.pitch - (usual ?? measure).pitch
        let lids = 1 - min(max(turned * Self.droopPerDegree, 0), 0.5)
        // The resting posture must still be learnable after a wide-eyed expression.
        // Never learn fully closed lids, even if the person blinked during calibration.
        let resting = min(usual?.eyes ?? openEyes, openEyes)
        let threshold = max(Self.raised * resting, Self.closed * openEyes)
        if lids > Self.raised, usual == nil || measure.eyes > threshold * lids {
            remember(measure.eyes, at: time)
        }
        guard let usual = usual ?? introduce(measure) else { return nil }
        let lift = smile.follow(measure.smile - usual.smile - Self.liftPerDegree * turned, at: time)
        return FaceMovement(yaw: yaw.follow(measure.yaw - usual.yaw, at: time), pitch: pitch.follow(turned, at: time),
                            roll: roll.follow(measure.roll - usual.roll, at: time),
                            closed: 1 - Self.rise(measure.eyes / (openEyes * lids), from: Self.closed, to: Self.raised),
                            smile: Self.rise(lift, from: 0.012, to: 0.04))
    }

    private mutating func remember(_ openness: Double, at time: Double) {
        eyes.append((time, openness))
        eyes.removeAll { $0.time < time - Self.memory }
        openEyes = max(eyes.map(\.value).sorted()[eyes.count * 3 / 4], .ulpOfOne)
    }

    private mutating func introduce(_ measure: FaceMeasure) -> FaceMeasure? {
        seen.append(measure)
        guard seen.count >= Self.introduction else { return nil }
        let middle = { [seen] (value: KeyPath<FaceMeasure, Double>) in seen.map { $0[keyPath: value] }.sorted()[seen.count / 2] }
        usual = FaceMeasure(yaw: middle(\.yaw), pitch: middle(\.pitch), roll: middle(\.roll),
                            eyes: middle(\.eyes), smile: middle(\.smile))
        return usual
    }

    /// 0 below the first value, 1 above the second one and a smooth way between them.
    private static func rise(_ value: Double, from low: Double, to high: Double) -> Double {
        let share = min(max((value - low) / (high - low), 0), 1)
        return share * share * (3 - 2 * share)
    }
}

/// The One Euro filter: a resting value is calmed strongly, a fast one follows almost without delay.
/// See https://gery.casiez.net/1euro/.
struct SteadyValue {
    /// Hertz. Lower ones calm more.
    var rest = 0.8
    /// How much a movement opens the filter.
    var speed = 0.02
    private var last: (time: Double, value: Double, change: Double)?

    init(rest: Double = 0.8, speed: Double = 0.02) { (self.rest, self.speed) = (rest, speed) }

    mutating func follow(_ value: Double, at time: Double) -> Double {
        guard let last, time > last.time else {
            if last == nil { last = (time, value, 0) }
            return last?.value ?? value
        }
        let passed = time - last.time
        let share = { (frequency: Double) in 1 / (1 + 1 / (2 * .pi * frequency * passed)) }
        let change = last.change + share(1) * ((value - last.value) / passed - last.change)
        let next = last.value + share(rest + speed * abs(change)) * (value - last.value)
        self.last = (time, next, change)
        return next
    }
}
