import CoreGraphics

struct ActiveGestureReaction {
    let reaction: ReactionKind
    let anchor: CGPoint
    let startedAt: Double

    func progress(at time: Double) -> Double { (time - startedAt) / reaction.duration }
}

/// Owns hold/release gating and a single animation on the capture queue.
struct GestureReactionPlayback {
    var configuration = GestureConfiguration() {
        didSet { if configuration != oldValue { reset() } }
    }
    private var trigger = GestureTriggerState()
    private(set) var active: ActiveGestureReaction?

    /// Measure the hold on the camera timeline. Vision may deliver the result several
    /// frames later, so start the animation on the frame that can actually show it.
    mutating func observe(_ observation: GestureObservation?, at time: Double, renderedAt frameTime: Double? = nil) {
        let frameTime = frameTime ?? time
        guard frameTime.isFinite, time.isFinite else { trigger.reset(); return }
        guard frameTime >= time else { return }
        expire(at: frameTime)
        guard configuration.enabled else { return }
        let assigned = observation.flatMap { configuration.reaction(for: $0.gesture) == nil ? nil : $0 }
        guard let event = trigger.update(observation: assigned, at: time),
              let reaction = configuration.reaction(for: event.gesture), active == nil else { return }
        active = ActiveGestureReaction(reaction: reaction, anchor: event.anchor, startedAt: frameTime)
    }

    /// A settings preview can run even when automatic gesture recognition is disabled.
    mutating func preview(_ reaction: ReactionKind, for gesture: GestureKind, at time: Double) {
        guard time.isFinite, reaction.compatibleGestures.contains(gesture) else { return }
        active = ActiveGestureReaction(reaction: reaction, anchor: CGPoint(x: 0.65, y: 0.42), startedAt: time)
    }

    mutating func expire(at time: Double) {
        // A frame still being analyzed when the user clicked Test can predate the preview.
        // Session changes call reset() explicitly.
        if let active, time.isFinite, active.progress(at: time) >= 1 { self.active = nil }
    }

    mutating func reset() {
        trigger.reset()
        active = nil
    }
}
