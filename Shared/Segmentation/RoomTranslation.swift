/// Match sparse, directed room edges. The live pixel (x, y) corresponds to (x + dx, y + dy)
/// in the empty room. Work from the original reference each time so errors cannot accumulate.
struct RoomTranslation {
    let x: Int
    let y: Int
    let offset: Int
    let overlapX: Range<Int>
    let overlapY: Range<Int>

    init?(_ frame: AccessorySamples, reference: RoomReference) {
        guard frame.isRoomSample, frame.width == reference.width, frame.height == reference.height else { return nil }
        let width = frame.width, height = frame.height
        let radius = max(1, width / 96)
        let edges = Self.landmarks(frame, reference: reference, radius: radius)
        var dx = 0, dy = 0
        if edges.count >= 12 {
            let maximum = Score(edges: edges)
            var best = Score()
            for v in -radius...radius {
                for u in -radius...radius {
                    let score = Score(edges: edges, live: frame.rgba, offset: v * width + u)
                    if score.total > best.total || (score.total == best.total && abs(u) + abs(v) < abs(dx) + abs(dy)) {
                        best = score
                        dx = u
                        dy = v
                    }
                }
            }
            guard best.matches(maximum) else { return nil }
        }
        x = dx
        y = dy
        offset = dy * width + dx
        overlapX = max(0, -dx)..<min(width, width - dx)
        overlapY = max(0, -dy)..<min(height, height - dy)
    }

    /// At the overlap boundary a fractional shift can expose a one-pixel strip with no match.
    /// Keep border pixels only where the object continues into the observed room.
    func trimFringes(_ changes: inout [UInt8], width: Int) {
        guard overlapX.count > 2, overlapY.count > 2 else { return }
        func trim(_ p: Int, inward: Int, along: Int) {
            let q = p + inward
            if changes[p] != 0, changes[q] == 0, changes[q - along] == 0, changes[q + along] == 0 {
                changes[p] = 0
            }
        }
        for y in overlapY.dropFirst().dropLast() {
            trim(y * width + overlapX.lowerBound, inward: 1, along: width)
            trim(y * width + overlapX.upperBound - 1, inward: -1, along: width)
        }
        for x in overlapX.dropFirst().dropLast() {
            trim(overlapY.lowerBound * width + x, inward: width, along: 1)
            trim((overlapY.upperBound - 1) * width + x, inward: -width, along: 1)
        }
    }

    /// Scan both axes, including edges between the sparse exposure samples. Keep the search cost bounded.
    private static func landmarks(_ frame: AccessorySamples, reference: RoomReference, radius: Int) -> [Edge] {
        let width = frame.width, height = frame.height
        guard min(width, height) > 2 * radius + 2 else { return [] }
        let step = max(2, width / 56)
        var edges = [Edge]()
        for increment in [1, width] {
            let horizontal = increment == 1
            let across = horizontal ? width : height
            let down = horizontal ? height : width
            for line in stride(from: radius, to: down - radius, by: step) {
                let start = horizontal ? line * width : line
                for i in radius..<(across - radius - 2) {
                    let p = start + i * increment, q = p + 2 * increment
                    guard frame.alpha[p] < 32, frame.alpha[q] < 32 else { continue }
                    let contrast = Self.contrast(reference.rgba, p, q)
                    if abs(contrast) >= 24 {
                        edges.append(Edge(p: p, q: q, contrast: max(-72, min(72, contrast))))
                    }
                }
            }
        }
        guard edges.count > 384 else { return edges }
        return (0..<384).map { edges[$0 * edges.count / 384] }
    }

    private static func contrast(_ image: [UInt8], _ p: Int, _ q: Int) -> Int {
        let a = p * 4, b = q * 4
        return (Int(image[a]) - Int(image[b]) + 2 * (Int(image[a + 1]) - Int(image[b + 1]))
                + Int(image[a + 2]) - Int(image[b + 2])) / 4
    }

    private struct Edge {
        let p: Int
        let q: Int
        let contrast: Int
    }

    /// Matching vertical edges alone cannot validate a vertical pan. Check both axes where available.
    private struct Score {
        var horizontal = 0, vertical = 0
        var total: Int { horizontal + vertical }

        init() {}

        init(edges: [Edge], live: [UInt8]? = nil, offset: Int = 0) {
            for edge in edges {
                var points = abs(edge.contrast)
                if let live {
                    let contrast = RoomTranslation.contrast(live, edge.p - offset, edge.q - offset)
                    points = min(points, max(0, edge.contrast > 0 ? contrast : -contrast))
                }
                if edge.q == edge.p + 2 { horizontal += points }
                else { vertical += points }
            }
        }

        func matches(_ maximum: Score) -> Bool {
            total * 5 >= maximum.total * 2
                && (maximum.horizontal < 480 || horizontal * 3 >= maximum.horizontal)
                && (maximum.vertical < 480 || vertical * 3 >= maximum.vertical)
        }
    }
}
