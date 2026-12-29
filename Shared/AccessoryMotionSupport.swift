/// Carry confirmation across overlapping objects and short, verified cable displacements.
enum AccessoryMotionSupport {
    struct Transfer {
        var inherited: [Bool]
        var vacated = [Int]()
    }

    /// Start from matching anchors bordering an unmatched pixel. Preserve component order
    /// so equidistant anchors with different reference colors keep their original priority.
    static func transfer(evidence: [UInt8], confirmed: [Bool], colors: [UInt8], rgba: [UInt8],
                         width: Int, height: Int) -> Transfer {
        var result = Transfer(inherited: [Bool](repeating: false, count: evidence.count))
        // Only new pixels need to inherit. A stationary component has none.
        guard confirmed.contains(true),
              evidence.indices.contains(where: { evidence[$0] > 200 && !confirmed[$0] }) else { return result }
        let unvisited: Int32 = -1, interior: Int32 = -2
        var source = [Int32](repeating: unvisited, count: evidence.count)
        let reach = max(2, width / 50)
        let labels = evidence.map { UInt8($0 > 200 ? 1 : 0) }
        PixelComponents.forEachRegion(labels, width: width, height: height) { region in
            let pixels = region.runs.joined()
            guard region.count >= 3, pixels.contains(where: { !confirmed[$0] }) else { return }
            var anchorCount = 0
            for pixel in pixels where confirmed[pixel] && matches(colors, pixel, rgba, pixel, tolerance: 40) {
                source[pixel] = interior
                anchorCount += 1
            }
            guard anchorCount >= 2, anchorCount * 5 >= region.count * 2 else { return }

            for pixel in pixels where source[pixel] == unvisited {
                visitNeighborhood(of: pixel, width: width, height: height) { neighbor in
                    if source[neighbor] == interior { source[neighbor] = Int32(neighbor) }
                }
            }
            var frontier = pixels.filter { source[$0] >= 0 }
            var start = 0
            for _ in 0..<reach {
                let end = frontier.count
                guard start < end else { break }
                for index in start..<end {
                    let pixel = frontier[index]
                    let anchor = source[pixel]
                    visitNeighborhood(of: pixel, width: width, height: height) { neighbor in
                        guard source[neighbor] == unvisited, evidence[neighbor] > 200,
                              matches(colors, Int(anchor), rgba, neighbor, tolerance: 40) else { return }
                        result.inherited[neighbor] = true
                        source[neighbor] = anchor
                        frontier.append(neighbor)
                    }
                }
                start = end
            }
        }
        transferShiftedCables(evidence: evidence, confirmed: confirmed, colors: colors, rgba: rgba,
                              width: width, height: height, result: &result)
        return result
    }

    private static func visitNeighborhood(of pixel: Int, width: Int, height: Int, _ visit: (Int) -> Void) {
        let x = pixel % width, y = pixel / width
        for ny in max(0, y - 1)...min(height - 1, y + 1) {
            for nx in max(0, x - 1)...min(width - 1, x + 1) {
                visit(ny * width + nx)
            }
        }
    }

    /// A narrow cable can move by its entire thickness between frames. Look for
    /// the same strip at a single offset only when its old location changed.
    private static func transferShiftedCables(evidence: [UInt8], confirmed: [Bool], colors: [UInt8], rgba: [UInt8],
                                              width: Int, height: Int, result: inout Transfer) {
        var lost = [UInt8](repeating: 0, count: evidence.count)
        var missing = 0
        for pixel in evidence.indices where confirmed[pixel] && evidence[pixel] <= 200
            && !matches(colors, pixel, rgba, pixel, tolerance: 60) {
            lost[pixel] = 1
            missing += 1
        }
        let minimumSpan = max(6, width / 50)
        guard missing >= minimumSpan else { return }
        let radius = max(2, width / 85)
        PixelComponents.forEachRegion(lost, width: width, height: height) { region in
            guard region.length >= minimumSpan,
                  region.count <= region.length * max(2, width / 100) else { return }
            let strip = region.pixels
            let samples = stride(from: 0, to: strip.count, by: max(1, (strip.count + 23) / 24)).map { strip[$0] }
            var bestScore = 0, bestDistance = Int.max, bestOffset = 0
            for dy in max(-region.top, -radius)...min(height - 1 - region.bottom, radius) {
                for dx in max(-region.left, -radius)...min(width - 1 - region.right, radius) {
                    let offset = dy * width + dx
                    let score = samples.count { source in
                        let target = source + offset
                        return evidence[target] > 200 && !confirmed[target] && matches(colors, source, rgba, target, tolerance: 32)
                    }
                    let distance = dx * dx + dy * dy
                    if score > bestScore || (score == bestScore && distance < bestDistance) {
                        bestScore = score
                        bestDistance = distance
                        bestOffset = offset
                    }
                }
            }
            guard bestScore * 4 >= samples.count * 3 else { return }
            for source in strip {
                let target = source + bestOffset
                if evidence[target] > 200 && !confirmed[target] && matches(colors, source, rgba, target, tolerance: 32) {
                    result.inherited[target] = true
                    result.vacated.append(source)
                }
            }
        }
    }

    private static func matches(_ reference: [UInt8], _ p: Int, _ current: [UInt8], _ q: Int, tolerance: Int) -> Bool {
        (0..<3).allSatisfy { abs(Int(reference[p * 4 + $0]) - Int(current[q * 4 + $0])) <= tolerance }
    }
}
