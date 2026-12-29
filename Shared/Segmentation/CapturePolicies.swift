import Foundation

/// How long a negative observation may be tolerated after the last positive one.
enum AbsenceDelay: Int, CaseIterable, Codable, Sendable {
    case immediate = 0, short = 1, normal = 3, long = 5

    var title: String {
        switch self {
        case .immediate: "Bei erster Abwesenheit"
        case .short: "Nach 1 Sekunde"
        case .normal: "Nach 3 Sekunden"
        case .long: "Nach 5 Sekunden"
        }
    }
}

enum CameraPrivacy: Equatable, Sendable {
    case off, checking, present, away, unavailable

    var coversCamera: Bool { self != .off && self != .present }
    var title: String {
        switch self {
        case .off: "Aus"
        case .checking: "Anwesenheit wird geprüft"
        case .present: "Person erkannt"
        case .away: "Abwesenheitsbild aktiv"
        case .unavailable: "Erkennung fehlgeschlagen · Bild verdeckt"
        }
    }
}

/// A presence observation belongs to exactly one version of the user's privacy setting.
/// Switching away and back to the same delay must also invalidate the old observation.
struct PrivacyPolicy: Equatable, Sendable {
    let delay: AbsenceDelay?
    let revision: UInt64

    static let off = Self(delay: nil, revision: 0)

    func resolve(_ observation: CameraPrivacy, revision: UInt64) -> CameraPrivacy {
        guard self.revision == revision else { return .checking }
        if delay != nil && observation == .off { return .checking }
        return observation
    }
}

/// One permission per interval of camera visibility. Rendering, device discovery,
/// compression and socket waits happen outside the lock. Only the final nonblocking
/// enqueue or write is serialized with a change in privacy or session.
final class PrivacyOutputGate: @unchecked Sendable {
    struct Permit: Sendable {
        fileprivate let gate: PrivacyOutputGate?
        let policy: PrivacyPolicy
        let generation: UInt64
        let coversCamera: Bool
        static let unrestricted = Self(gate: nil, policy: .off, generation: 0, coversCamera: false)

        var isCurrent: Bool { commit { true } == true }

        func commit<T>(_ body: () -> T) -> T? {
            guard let gate else { return body() }
            return gate.lock.withLock {
                guard gate.generation == generation else { return nil }
                return body()
            }
        }
    }

    private let lock = NSLock()
    private var policy = PrivacyPolicy.off
    private var covered = false
    private var generation: UInt64 = 0

    func setPolicy(_ policy: PrivacyPolicy) {
        lock.withLock {
            self.policy = policy
            generation &+= 1
        }
    }

    func invalidate() { lock.withLock { generation &+= 1 } }

    func beginFrame(_ observation: CameraPrivacy, revision: UInt64) -> Permit {
        lock.withLock {
            let shouldCover = policy.resolve(observation, revision: revision).coversCamera
            if shouldCover != covered {
                covered = shouldCover
                generation &+= 1
            }
            return Permit(gate: self, policy: policy, generation: generation, coversCamera: shouldCover)
        }
    }
}

/// A fresh session always begins covered. Two distinct observations are required to
/// reveal the camera. A detector error or a long gap must never reuse a stale result.
struct PresenceGate {
    private(set) var state: CameraPrivacy = .checking
    private var lastObservation: Double?
    private var lastSeen: Double?
    private var positives = 0

    mutating func observe(_ present: Bool?, at time: Double, delay: AbsenceDelay) -> CameraPrivacy {
        guard time.isFinite, let present else {
            self = PresenceGate()
            state = .unavailable
            return state
        }
        if let lastObservation {
            if time == lastObservation { return state }
            if time < lastObservation || time - lastObservation > 1 { self = PresenceGate() }
        }
        lastObservation = time
        if present {
            lastSeen = time
            positives = min(2, positives + 1)
            if positives == 2 { state = .present }
            else if state != .present { state = .checking }
        } else {
            positives = 0
            if state != .present || time - (lastSeen ?? time) >= Double(delay.rawValue) { state = .away }
        }
        return state
    }
}

/// Runtime-only reductions. The output stream format and saved model profiles stay intact.
enum CaptureQuality: Int, Equatable, Sendable {
    case full, reduced, economical

    var title: String {
        switch self {
        case .full: "Volle Qualität"
        case .reduced: "Reduzierte Last"
        case .economical: "Sparbetrieb"
        }
    }

    func frameRate(for output: OutputConfiguration) -> Int32 {
        switch self {
        case .full: output.sanitized.frameRate
        case .reduced: min(24, output.sanitized.frameRate)
        case .economical: min(15, output.sanitized.frameRate)
        }
    }

    func applying(to base: SegmentationConfiguration) -> SegmentationConfiguration {
        guard self != .full else { return base }
        var copy = base
        var settings = copy.appleSettings.sanitized
        let cap = self == .reduced ? 640 : 384
        settings.analysisWidth = settings.analysisWidth == 0 ? cap : min(settings.analysisWidth, cap)
        if self == .economical {
            settings.quality = .fast
            settings.accessoryDetail = .standard
        } else {
            if settings.quality == .accurate { settings.quality = .balanced }
            if settings.accessoryDetail == .veryFine { settings.accessoryDetail = .fine }
        }
        copy.appleSettings = settings
        return copy
    }
}

/// Sample end-to-end processing cost in one-second windows. React to heat immediately,
/// require sustained pressure for a downgrade, and recover one level at a time.
struct CaptureLoadGovernor {
    private(set) var quality: CaptureQuality = .full
    private var windowStart: Double?
    private var total = 0.0
    private var samples = 0
    private var overloaded = 0
    private var spare = 0

    mutating func record(cost: Double, at time: Double, output: OutputConfiguration,
                         thermal: ProcessInfo.ThermalState, lowPower: Bool, covered: Bool = false) {
        guard time.isFinite, cost.isFinite, cost >= 0 else { return }
        let floor: CaptureQuality
        switch thermal {
        case .serious, .critical: floor = .economical
        case .nominal, .fair: floor = lowPower ? .reduced : .full
        @unknown default: floor = .reduced
        }
        if floor.rawValue > quality.rawValue { change(to: floor) }
        // A cheap pause screen is not evidence that the full camera workflow can run faster.
        // Thermal and system low-power limits still apply during absence.
        if covered {
            if windowStart != nil { change(to: quality) }
            return
        }
        if let start = windowStart, time < start || time - start > 3 {
            change(to: quality)
        }
        if windowStart == nil { windowStart = time }
        total += cost
        samples += 1
        guard let start = windowStart, time - start >= 1 else { return }
        let average = total / Double(samples)
        let busy = average * Double(quality.frameRate(for: output))
        let higher: CaptureQuality = quality == .economical ? .reduced : .full
        let wouldRecover = average * Double(higher.frameRate(for: output)) < 0.65
        overloaded = busy > 0.90 ? overloaded + 1 : 0
        spare = wouldRecover && floor.rawValue < quality.rawValue ? spare + 1 : 0
        windowStart = time
        samples = 0
        total = 0
        if overloaded >= 2, quality != .economical {
            change(to: quality == .full ? .reduced : .economical)
        } else if spare >= 6 {
            change(to: higher)
        }
    }

    private mutating func change(to level: CaptureQuality) {
        self = CaptureLoadGovernor()
        quality = level
    }
}
