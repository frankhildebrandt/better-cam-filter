import CoreImage

/// Bridges asynchronous gesture observations into the synchronous video compositor.
final class GestureReactionProcessor {
    private let worker = GestureAnalysisWorker()
    private lazy var renderer = ReactionRenderer()
    private var playback = GestureReactionPlayback()
    private var manual = GestureReactionPlayback()
    private var lastObservationTime = -Double.infinity
    private var awaitingRelease = false
    private var releaseStarted: Double?
    private(set) var detectedGesture: GestureKind?
    private(set) var error: String?

    var configuration = GestureConfiguration() {
        didSet {
            guard configuration != oldValue else { return }
            reset()
        }
    }
    var rehearsing = false {
        didSet {
            guard oldValue != rehearsing else { return }
            // A held hand stays blocked across rapid toggles, settings edits and delayed observations.
            if !rehearsing { awaitingRelease = true }
            releaseStarted = nil
            reset()
        }
    }

    func reset() {
        worker.reset()
        var effective = configuration
        if rehearsing { effective.enabled = true }
        playback.configuration = effective
        playback.reset()
        manual.reset()
        detectedGesture = nil
        error = nil
        lastObservationTime = -Double.infinity
    }

    func preview(_ reaction: ReactionKind, for gesture: GestureKind, at time: Double) {
        manual.preview(reaction, for: gesture, at: time)
    }

    func endPreview() {
        rehearsing = false
        manual.reset()
    }

    /// Only the settings preview may receive button tests and rehearsed hand gestures.
    func frame(for image: CIImage, at time: Double) -> (live: ReactionLayers, local: ReactionLayers?) {
        let enabled = configuration.enabled || rehearsing
        if enabled { worker.submit(image, at: time) }
        return frame(for: image, at: time, observation: enabled ? worker.snapshot(at: time) : nil)
    }

    func frame(for image: CIImage, at time: Double, observation result: GestureAnalysisResult?)
        -> (live: ReactionLayers, local: ReactionLayers?) {
        if configuration.enabled || rehearsing {
            detectedGesture = result?.observation?.gesture
            error = result?.error
            // Only completed analyses advance the hold. A pending result may still
            // arrive with a capture time earlier than the current frame.
            if let result, result.time > lastObservationTime {
                if awaitingRelease && !rehearsing { updateRelease(with: result) }
                if rehearsing || !awaitingRelease {
                    playback.observe(result.observation, at: result.time, renderedAt: time)
                }
                lastObservationTime = result.time
            }
        }
        playback.expire(at: time)
        manual.expire(at: time)
        func layers(for active: ActiveGestureReaction?) -> ReactionLayers? {
            guard let active, time >= active.startedAt else { return nil }
            return renderer.frame(reaction: active.reaction, progress: active.progress(at: time),
                                  anchor: active.anchor, bounds: image.extent)
        }
        let automatic = layers(for: playback.active)
        let test = layers(for: manual.active)
        return (rehearsing ? .empty : automatic ?? .empty, test ?? (rehearsing ? automatic : nil))
    }

    /// One missed Vision result must not arm a held test gesture for the live call.
    private func updateRelease(with result: GestureAnalysisResult) {
        guard result.observation == nil && result.error == nil else {
            releaseStarted = nil
            return
        }
        if releaseStarted == nil || result.time - lastObservationTime > 0.5 { releaseStarted = result.time }
        if let start = releaseStarted, result.time - start >= 0.25 {
            awaitingRelease = false
            releaseStarted = nil
        }
    }
}
