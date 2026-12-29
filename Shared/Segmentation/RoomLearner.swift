import Foundation

/// Small per-reference seed passed to the composition queue when room settings change.
struct RoomLearningSetup: Sendable {
    let key: UUID
    let enabled: Bool
    let adaptation: RoomAdaptation
}

/// Learn slowly changing illumination in reference coordinates, never a replacement background.
/// Only the composition queue owns this state. No live pixels survive an observation.
final class RoomLearner {
    let key: UUID
    var enabled: Bool
    var protectedPixels = [UInt8]()
    private(set) var adaptation: RoomAdaptation
    private var lastSample: Double?
    private var tiles = [Tile](repeating: Tile(), count: RoomAdaptation.count)
    private var status = RoomLearningStatus.waiting

    init(_ setup: RoomLearningSetup) {
        key = setup.key
        enabled = setup.enabled
        adaptation = setup.adaptation
    }

    var report: RoomLearningReport {
        RoomLearningReport(key: key, status: enabled ? status : .paused, adaptation: adaptation)
    }

    func suspend(_ reason: RoomLearningStatus = .waiting) {
        if lastSample != nil {
            tiles = [Tile](repeating: Tile(), count: RoomAdaptation.count)
            lastSample = nil
        }
        status = reason
    }

    /// Two observations a second suffice for gradual light drift. Require a confident match to
    /// the unmodified photo, including when a profile was selected manually.
    func observe(_ frame: AccessorySamples, reference: RoomReference, alignment: RoomAlignment,
                 accessories: [UInt8], held: [UInt8], time: Double) {
        guard enabled else { suspend(.paused); return }
        guard time.isFinite, alignment.agreement >= 0.75,
              frame.width == RoomAdaptation.width, frame.height == RoomAdaptation.height,
              protectedPixels.isEmpty || protectedPixels.count == frame.alpha.count,
              accessories.count == frame.alpha.count, held.count == frame.alpha.count else {
            suspend()
            return
        }
        if let lastSample {
            if time < lastSample || time - lastSample > 1.5 { suspend() }
            else if time - lastSample < 0.5 { return }
        }
        lastSample = time
        var stable = 0
        for index in tiles.indices {
            let light = measurement(index, frame: frame, reference: reference, alignment: alignment,
                                    accessories: accessories, held: held)
            if let target = tiles[index].confirm(light) {
                adaptation.approach(target, at: index)
                stable += 1
            }
        }
        status = stable > 0 ? .learning : .waiting
    }

    /// Reject entire 16×16 tiles touched by people or equipment. A clipped or newly exposed
    /// tile cannot contribute. Sample the remaining background against the original photograph.
    private func measurement(_ tile: Int, frame: AccessorySamples, reference: RoomReference,
                             alignment: RoomAlignment, accessories: [UInt8], held: [UInt8]) -> Int? {
        let shift = alignment.translation
        let size = RoomAdaptation.tileSize
        let left = tile % RoomAdaptation.columns * size - shift.x
        let top = tile / RoomAdaptation.columns * size - shift.y
        guard left >= 0, top >= 0, left + size <= frame.width, top + size <= frame.height else { return nil }
        var sum = 0, count = 0
        for row in 0..<size {
            let start = (top + row) * frame.width + left
            for x in 0..<size {
                let p = start + x
                guard frame.alpha[p] < 16, held[p] == 0, accessories[p] == 0,
                      protectedPixels.isEmpty || protectedPixels[p] == 0 else { return nil }
                guard row % 4 == 2, x % 4 == 2 else { continue }
                guard let change = alignment.backgroundLight(p, empty: reference.rgba, live: frame.rgba) else { continue }
                sum += change
                count += 1
            }
        }
        guard count >= 14 else { return nil }
        return sum / count
    }

    /// Four consistent observations prevent short shadows, transient highlights and occlusions
    /// from becoming part of a profile. Absolute targets allow the learned value to return to zero.
    private struct Tile {
        private var candidate = 0
        private var streak = 0

        mutating func confirm(_ observation: Int?) -> Int? {
            guard let observation else { streak = 0; return nil }
            if streak == 0 || abs(candidate - observation) > 4 {
                candidate = observation
                streak = 1
                return nil
            }
            streak = min(4, streak + 1)
            return streak == 4 ? observation : nil
        }
    }
}
