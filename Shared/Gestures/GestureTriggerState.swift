import Foundation

struct GestureObservation: Equatable, Sendable {
    let gesture: GestureKind
    /// Image coordinates, normalized to 0...1 with the origin at the bottom left.
    let anchor: CGPoint
}

struct GestureTriggerState: Sendable {
    private let holdDuration = 0.6
    // At 15 FPS a 10 Hz analysis request can land every other frame (133 ms).
    // One missed detection then puts the next matching observation 267 ms away.
    private let maximumGap = 0.34
    private let releaseDuration = 0.25
    private let maximumDrift: CGFloat = 0.16

    private struct Sample: Sendable {
        let observation: GestureObservation?
        let time: Double
    }

    private var samples = [Sample]()
    private var lastSeenAt: Double?
    private var fired: GestureKind?

    mutating func reset() {
        samples.removeAll(keepingCapacity: true)
        lastSeenAt = nil
        fired = nil
    }

    mutating func update(observation: GestureObservation?, at time: Double, canFire: Bool = true) -> GestureObservation? {
        guard time.isFinite else { reset(); return nil }
        if let last = samples.last, time < last.time || time - last.time > maximumGap { reset() }

        let valid = observation.flatMap {
            (0...1).contains($0.anchor.x) && (0...1).contains($0.anchor.y) ? $0 : nil
        }
        if let lastSeenAt, time - lastSeenAt > (valid == nil ? releaseDuration : maximumGap) { reset() }
        samples.removeAll { time - $0.time > holdDuration + maximumGap }
        if samples.last?.time == time { samples.removeLast() }
        samples.append(Sample(observation: valid, time: time))
        guard let valid else { return nil }
        lastSeenAt = time
        guard fired != valid.gesture else { return nil }

        var matches = 0, misses = 0, previousMatch = time
        for sample in samples.reversed() {
            guard previousMatch - sample.time <= maximumGap else { break }
            guard let pose = sample.observation, pose.gesture == valid.gesture else {
                misses += 1
                continue
            }
            guard hypot(pose.anchor.x - valid.anchor.x, pose.anchor.y - valid.anchor.y) <= maximumDrift else { break }
            matches += 1
            previousMatch = sample.time
            if fired != nil, misses == 0, time - sample.time >= releaseDuration {
                // A deliberate change of pose also releases the preceding gesture.
                fired = nil
                samples.removeAll { $0.time < sample.time }
            }
            // A short outlier is common. Require the intended pose in at least
            // three quarters of the samples so alternating guesses cannot fire.
            if canFire, time - sample.time + 0.000001 >= holdDuration, matches >= 3, matches >= misses * 3 {
                fired = valid.gesture
                samples.removeAll(keepingCapacity: true)
                samples.append(Sample(observation: valid, time: time))
                return valid
            }
        }
        return nil
    }
}
