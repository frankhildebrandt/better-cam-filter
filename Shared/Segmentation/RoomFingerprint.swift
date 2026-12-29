import Foundation

extension AccessorySamples {
    var isRoomSample: Bool {
        (1...1024).contains(width) && (1...1024).contains(height)
            && alpha.count == width * height && rgba.count == alpha.count * 4
    }
}

/// Four two-bit comparisons per cell. Zero means hidden, one flat, two lighter and three darker.
/// Neither the cell brightness nor a camera image is kept.
struct RoomFingerprint: Codable, Equatable, Sendable {
    private static let columns = 16, rows = 9
    fileprivate static let count = columns * rows
    fileprivate let cells: Data

    /// Compare immediate and wider neighbors in both axes of the same normalized grid.
    private static let pairs: [(start: Int, end: Int, shift: Int)] = {
        var result = [(Int, Int, Int)]()
        for i in 0..<count {
            for (slot, offset) in [(1, 0), (0, 1), (3, 0), (0, 3)].enumerated() {
                let x = i % columns + offset.0, y = i / columns + offset.1
                if x < columns, y < rows { result.append((i, y * columns + x, slot * 2)) }
            }
        }
        return result
    }()

    private static let allowedBits: [UInt8] = {
        var allowed = [UInt8](repeating: 0, count: count)
        for pair in pairs { allowed[pair.start] |= 3 << pair.shift }
        return allowed
    }()

    init?(_ frame: AccessorySamples) {
        guard frame.isRoomSample, frame.width >= Self.columns, frame.height >= Self.rows else { return nil }
        let values = Self.brightness(in: frame)
        var codes = [UInt8](repeating: 0, count: Self.count)
        for pair in Self.pairs where values[pair.start] >= 0 && values[pair.end] >= 0 {
            let difference = values[pair.end] - values[pair.start]
            let code: UInt8 = abs(difference) < 14 ? 1 : (difference > 0 ? 2 : 3)
            codes[pair.start] |= code << pair.shift
        }
        self.init(codes: codes)
    }

    fileprivate init?(codes: [UInt8]) {
        cells = Data(codes)
        guard isValid else { return nil }
    }

    /// Mask the whole cell and a one-cell margin even when just part of a person touches it.
    private static func brightness(in frame: AccessorySamples) -> [Int] {
        var values = [Int](repeating: 0, count: count)
        for i in values.indices {
            let x = i % columns, y = i / columns
            let xs = x * frame.width / columns..<(x + 1) * frame.width / columns
            let ys = y * frame.height / rows..<(y + 1) * frame.height / rows
            var total = 0
            scan: for row in ys {
                for column in xs {
                    let p = row * frame.width + column
                    if frame.alpha[p] >= 32 {
                        for ny in max(0, y - 1)...min(rows - 1, y + 1) {
                            for nx in max(0, x - 1)...min(columns - 1, x + 1) { values[ny * columns + nx] = -1 }
                        }
                        break scan
                    }
                    total += 3 * Int(frame.rgba[p * 4]) + 6 * Int(frame.rgba[p * 4 + 1]) + Int(frame.rgba[p * 4 + 2])
                }
            }
            if values[i] >= 0 { values[i] = total / (10 * xs.count * ys.count) }
        }
        return values
    }

    var isValid: Bool { similarity(to: self) != nil }

    /// Only jointly visible, informative comparisons count. Blank walls never inflate the score.
    func similarity(to other: Self) -> Double? {
        guard cells.count == Self.count, other.cells.count == Self.count else { return nil }
        var left = Coverage(), right = Coverage()
        var common = 0, edges = 0, agreements = 0, partial = 0
        for (i, pair) in zip(cells, other.cells).enumerated() {
            let (a, b) = pair
            guard (a | b) & ~Self.allowedBits[i] == 0 else { return nil }
            for shift in [0, 2, 4, 6] {
                let first = Int((a >> shift) & 3), second = Int((b >> shift) & 3)
                guard first > 0, second > 0 else { continue }
                common += 1
                guard first > 1 || second > 1 else { continue }
                left.add(first, axis: shift % 4)
                right.add(second, axis: shift % 4)
                edges += 1
                if first == second { agreements += 1 }
                if first == 1 || second == 1 { partial += 1 }
            }
        }
        guard common >= 56, left.informative, right.informative else { return nil }
        return (Double(agreements) + Double(partial) * 0.25) / Double(edges)
    }

    /// Require structure along both axes and at least one contrast reversal to exclude simple gradients.
    private struct Coverage {
        var directions = [Int](repeating: 0, count: 4)

        mutating func add(_ code: Int, axis: Int) {
            if code > 1 { directions[axis + code - 2] += 1 }
        }

        var informative: Bool {
            let horizontal = directions[0] + directions[1], vertical = directions[2] + directions[3]
            return horizontal + vertical >= 24 && min(horizontal, vertical) >= 6
                && max(min(directions[0], directions[1]), min(directions[2], directions[3])) >= 4
        }
    }
}

/// Learn only comparisons that are visible frequently and agree across the sampling interval.
struct RoomFingerprintLearning {
    private var samples = 0
    private var votes = [SIMD4<UInt8>](repeating: .zero, count: RoomFingerprint.count * 4)

    mutating func observe(_ frame: AccessorySamples) {
        guard samples < 255 else { return }
        samples += 1
        guard let fingerprint = RoomFingerprint(frame) else { return }
        for (cell, codes) in fingerprint.cells.enumerated() {
            for slot in 0..<4 {
                let code = Int((codes >> (2 * slot)) & 3)
                if code != 0 { votes[cell * 4 + slot][code] += 1 }
            }
        }
    }

    func fingerprint() -> RoomFingerprint? {
        guard samples >= 12 else { return nil }
        var codes = [UInt8](repeating: 0, count: RoomFingerprint.count)
        for (index, counts) in votes.enumerated() {
            let visible = Int(counts[1]) + Int(counts[2]) + Int(counts[3])
            guard visible * 2 >= samples else { continue }
            for code in 1...3 where Int(counts[code]) * 4 >= visible * 3 {
                codes[index / 4] |= UInt8(code) << (2 * (index % 4))
            }
        }
        return RoomFingerprint(codes: codes)
    }
}
