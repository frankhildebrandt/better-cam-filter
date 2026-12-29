import Foundation

enum RoomMode: Equatable, Sendable {
    case manual(RoomProfile?)
    case automatic([RoomProfile])

    var usesVision: Bool {
        if case .manual(nil) = self { return false }
        return true
    }

    var sampleWidth: Int {
        switch self {
        case .manual(let profile): profile?.reference?.width ?? 320
        case .automatic: AccessoryDetail.standard.rawValue
        }
    }
}

enum RoomDetection: Equatable, Sendable {
    case searching, unknown, ambiguous, matched(UUID)

    var profileID: UUID? {
        if case .matched(let id) = self { return id }
        return nil
    }
}

/// Only commit a view after three consistent half-second samples. A short occlusion keeps the previous view.
struct RoomRecognition {
    private(set) var status = RoomDetection.searching
    private(set) var active: RoomProfile?
    private var lastSample: Double?
    private var candidate: UUID?
    private var confirmations = 0
    private var misses = 0
    var confirmedForLearning: Bool { active != nil && misses == 0 && confirmations >= 3 }

    mutating func observe(_ frame: AccessorySamples, time: Double, profiles: [RoomProfile]) {
        guard time.isFinite else { self = Self(); return }
        if let lastSample {
            let gap = time - lastSample
            if gap < 0 || gap > 1.5 { self = Self() }
            else if gap < 0.5 { return }
        }
        lastSample = time
        let result = Self.classify(frame, profiles: profiles)
        let id = result.profileID
        confirmations = id == candidate ? min(3, confirmations + 1) : 1
        candidate = id
        if let id, confirmations >= 3 {
            active = profiles.first { $0.id == id }
            status = result
            misses = 0
        } else if let active {
            misses = active.id == id ? 0 : misses + 1
            if misses >= 3 {
                self.active = nil
                status = id == nil ? result : .searching
                misses = 0
            }
        } else if id != nil {
            status = .searching
        } else if confirmations >= 3 {
            status = result
        }
    }

    private static func classify(_ frame: AccessorySamples, profiles: [RoomProfile]) -> RoomDetection {
        let view = profiles.contains { $0.fingerprint != nil } ? RoomFingerprint(frame) : nil
        var best: RoomProfile?
        var highest = 0.0, second = 0.0
        for profile in profiles {
            guard let score = profile.score(in: frame, view: view) else { continue }
            if score > highest {
                best = profile
                second = highest
                highest = score
            } else { second = max(second, score) }
        }
        guard let best, highest >= 0.80 else { return .unknown }
        guard highest - second >= 0.09 else { return .ambiguous }
        return .matched(best.id)
    }
}

private extension RoomProfile {
    /// Mobile accessories never supply the room identity. Compare the visible room structure.
    func score(in frame: AccessorySamples, view: RoomFingerprint?) -> Double? {
        guard let fingerprint, let view, let structure = fingerprint.similarity(to: view) else { return nil }
        guard let reference else { return structure }
        guard let agreement = RoomDifference.agreement(in: frame, reference: reference),
              agreement >= 0.62, structure >= 0.60 else { return nil }
        return 0.55 * structure + 0.45 * min(1, agreement / 0.8)
    }
}
