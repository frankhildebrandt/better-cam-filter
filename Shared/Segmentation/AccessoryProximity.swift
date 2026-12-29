/// One bounded distance map shared by every candidate in a material pass.
struct AccessoryProximity {
    let distance: [UInt8]
    private let anchor: [Int32]
    private let width: Int
    private let reach: Int

    init(_ alpha: [UInt8], width: Int, height: Int, reach: Int) {
        self.width = width
        self.reach = reach
        var distance = [UInt8](repeating: 255, count: alpha.count)
        var anchor = [Int32](repeating: -1, count: alpha.count)
        // Only pixels within reach of an anchor can contribute. Start a wave at
        // the silhouette boundary; the room and interior need no neighbor search.
        var frontier = [Int]()
        for pixel in alpha.indices where alpha[pixel] > 200 {
            distance[pixel] = 0
            anchor[pixel] = Int32(pixel)
            let x = pixel % width
            if (x > 0 && alpha[pixel - 1] <= 200)
                || (x + 1 < width && alpha[pixel + 1] <= 200)
                || (pixel >= width && alpha[pixel - width] <= 200)
                || (pixel + width < alpha.count && alpha[pixel + width] <= 200) {
                frontier.append(pixel)
            }
        }
        var cursor = 0
        for step in 1...reach {
            let end = frontier.count
            guard cursor < end else { break }
            let nextDistance = UInt8(step)
            while cursor < end {
                let pixel = frontier[cursor]
                cursor += 1
                let x = pixel % width, y = pixel / width
                for ny in max(0, y - 1)...min(height - 1, y + 1) {
                    for nx in max(0, x - 1)...min(width - 1, x + 1) {
                        let next = ny * width + nx
                        if distance[next] > nextDistance {
                            distance[next] = nextDistance
                            anchor[next] = anchor[pixel]
                            if step < reach { frontier.append(next) }
                        } else if distance[next] == nextDistance && anchor[next] != anchor[pixel],
                                  Self.squaredDistance(next, Int(anchor[pixel]), width: width)
                                    < Self.squaredDistance(next, Int(anchor[next]), width: width) {
                            anchor[next] = anchor[pixel]
                        }
                    }
                }
            }
        }
        self.distance = distance
        self.anchor = anchor
    }

    private static func squaredDistance(_ a: Int, _ b: Int, width: Int) -> Int {
        let dx = a % width - b % width, dy = a / width - b / width
        return dx * dx + dy * dy
    }

    /// Count added pixels and support in one traversal, rejecting overlarge regions early.
    func contact(for candidate: AccessoryCandidate, result: [UInt8], person: [UInt8],
                 shoulder: Range<Int>?, limit: Int) -> (pixel: Int, anchor: Int, added: Int)? {
        var added = 0, support = 0, closest = candidate.pixels[0]
        for pixel in candidate.pixels {
            if Int(distance[pixel]) <= reach {
                support += 1
                if distance[pixel] < distance[closest] { closest = pixel }
            }
            if result[pixel] < 128 {
                guard pixel >= 2 * width, added < limit else { return nil }
                added += 1
            }
        }
        if support >= max(2, width / 100) { return (closest, Int(anchor[closest]), added) }
        guard let shoulder, let contact = candidate.shoulderContact(
            person: person, rows: shoulder, width: width, reach: reach
        ) else { return nil }
        return (contact.pixel, contact.anchor, added)
    }
}
