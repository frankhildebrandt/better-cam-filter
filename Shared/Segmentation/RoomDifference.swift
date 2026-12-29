/// Keep only current foreground changes connected to the person or nearby equipment.
/// The previous frame lowers the contrast threshold but can never fill a vacated position.
struct RoomDifference {
    private var previous = [UInt8]()
    private var lastTime: Double?
    private var lastWidth = 0

    static func agreement(in frame: AccessorySamples, reference: RoomReference) -> Double? {
        RoomAlignment(frame, reference: reference)?.agreement
    }

    mutating func mask(in frame: AccessorySamples, reference: RoomReference, time: Double,
                       learner: RoomLearner? = nil, held: [UInt8] = [], canLearn: Bool = true) -> [UInt8] {
        let empty = [UInt8](repeating: 0, count: frame.alpha.count)
        guard time.isFinite, let alignment = RoomAlignment(frame, reference: reference), alignment.agreement >= 0.58 else {
            learner?.suspend()
            self = Self()
            return empty
        }
        var result = empty
        defer {
            if canLearn {
                learner?.observe(frame, reference: reference, alignment: alignment, accessories: result,
                                 held: held, time: time)
            } else {
                learner?.suspend(.paused)
            }
        }
        guard let top = frame.alpha.firstIndex(where: { $0 > 200 }),
              let bottom = frame.alpha.lastIndex(where: { $0 > 200 }),
              bottom / frame.width - top / frame.width >= frame.height / 7,
              frame.alpha.count(where: { $0 > 200 }) >= max(8, frame.alpha.count / 100) else {
            self = Self()
            return empty
        }
        let width = frame.width, height = frame.height
        let continuous = lastTime.map { time >= $0 && time - $0 <= 0.3 } ?? false
        if !continuous || lastWidth != width || previous.count != empty.count { previous = empty }
        lastTime = time
        lastWidth = width

        var changes = empty
        var boundary = [Int]()
        let shift = alignment.translation
        let adaptation = learner?.adaptation
        for y in shift.overlapY {
            for x in shift.overlapX {
                let p = y * width + x
                guard frame.alpha[p] < 48 else { continue }
                let threshold = previous[p + shift.offset] == 0 ? RoomAlignment.enter : RoomAlignment.hold
                guard alignment.difference(p, empty: reference.rgba, live: frame.rgba,
                                           adaptation: adaptation) >= threshold else { continue }
                if Self.touches(p, in: frame.alpha, width: width) {
                    boundary.append(p)
                } else {
                    changes[p] = 255
                }
            }
        }
        shift.trimFringes(&changes, width: width)
        let candidates = PixelComponents.compactMap(changes, width: width, height: height) {
            Candidate($0, width: width, height: height, visible: shift.overlapX)
        }
        var detached = [Candidate]()
        let torso = (2 * (top / width) + bottom / width) / 3
        for candidate in candidates {
            if candidate.near(frame.alpha, width: width, reach: max(3, width / 18), torso: torso)
                || candidate.pointsAtPerson(frame.alpha, width: width) {
                candidate.paint(&result)
            } else if candidate.slender {
                detached.append(candidate)
            }
        }
        if !detached.isEmpty && result.contains(255) {
            let anchors = result
            for piece in detached where piece.near(anchors, width: width, reach: max(2, width / 48), torso: 0) {
                piece.paint(&result)
            }
        }
        let accepted = result
        for p in boundary where Self.touches(p, in: accepted, width: width) { result[p] = 255 }
        if shift.offset == 0 {
            previous = result
        } else {
            previous = empty
            for p in result.indices where result[p] != 0 { previous[p + shift.offset] = 255 }
        }
        return result
    }

    /// Separate the fringe around the person before finding components. Restore only touching object ends.
    private static func touches(_ p: Int, in mask: [UInt8], width: Int) -> Bool {
        let x = p % width
        return (x > 0 && mask[p - 1] >= 48) || (x + 1 < width && mask[p + 1] >= 48)
            || (p >= width && mask[p - width] >= 48) || (p + width < mask.count && mask[p + width] >= 48)
    }
}

private extension RoomDifference {
    struct Candidate {
        let region: PixelComponents.Region
        let slender: Bool
        let fromLeft: Bool
        let fromRight: Bool

        /// Slender cables and arms may enter from any edge. A broader backrest must flank the torso.
        init?(_ region: PixelComponents.Region, width: Int, height: Int, visible: Range<Int>) {
            let span = region.right - region.left + 1, rise = region.bottom - region.top + 1
            guard region.count >= max(4, width / 80), region.count <= width * height / 4 else { return nil }
            slender = region.count <= region.length * max(3, width / 16)
                && (region.length <= max(6, width / 10) || region.count * 3 <= region.length * region.length)
            let backrest = rise >= height / 4 && span <= width * 3 / 5 && rise * 3 >= span * 2
                && (rise > span || region.bottom >= height * 7 / 8)
                && (region.top > 0 || region.bottom < height - 1)
            guard slender || backrest else { return nil }
            fromLeft = region.left == visible.lowerBound
            fromRight = region.right == visible.upperBound - 1
            if fromLeft || fromRight {
                let border = region.runs.count {
                    $0.lowerBound % width == visible.lowerBound || ($0.upperBound - 1) % width == visible.upperBound - 1
                }
                guard border <= max(3, height / 9) else { return nil }
            }
            self.region = region
        }

        /// A side-mounted boom can swing away from the face. Require its tip to point at a person
        /// on the same scanline, and a long, thin footprint extending inwards from just one edge.
        func pointsAtPerson(_ person: [UInt8], width: Int) -> Bool {
            let span = region.right - region.left + 1, height = person.count / width
            guard slender, fromLeft != fromRight, span >= max(8, width / 6),
                  span >= region.length * 2 / 3, region.count <= span * max(2, width / 25) else { return false }
            let gap = width / 6
            for run in region.runs {
                let y = run.lowerBound / width
                guard y > height / 12, y < height * 9 / 10 else { continue }
                let tip = (fromLeft ? run.upperBound - 1 : run.lowerBound) % width
                guard abs(tip - (fromLeft ? region.right : region.left)) <= max(1, span / 10) else { continue }
                let left = fromLeft ? tip : max(0, tip - gap)
                let right = fromLeft ? min(width - 1, tip + gap) : tip
                if person[(y * width + left)...(y * width + right)].contains(where: { $0 > 200 }) { return true }
            }
            return false
        }

        func near(_ anchors: [UInt8], width: Int, reach: Int, torso: Int) -> Bool {
            let height = anchors.count / width
            var needed = slender ? 1 : max(2, height / 14)
            for run in region.runs {
                let row = run.lowerBound / width
                guard slender || row + reach >= torso else { continue }
                let left = max(0, run.lowerBound - row * width - reach)
                let right = min(width, run.upperBound - row * width + reach)
                for y in max(0, row - reach)...min(height - 1, row + reach) {
                    if anchors[(y * width + left)..<(y * width + right)].contains(where: { $0 > 200 }) {
                        needed -= 1
                        if needed == 0 { return true }
                        break
                    }
                }
            }
            return false
        }

        func paint(_ result: inout [UInt8]) {
            for run in region.runs {
                for pixel in run { result[pixel] = 255 }
            }
        }
    }
}
