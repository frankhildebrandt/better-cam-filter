/// Fit exposure and white balance from visible room samples. A gradual light change across the
/// room is measured separately so a desk lamp or window does not create a foreground region.
struct RoomLighting {
    let table: [Int]
    let columns: [Int]
    let rows: [Int]

    init?(_ frame: AccessorySamples, reference: RoomReference, offset: Int, samples: [Int]) {
        let live = frame.rgba, empty = reference.rgba
        var histogram = [Int](repeating: 0, count: 3 * 511)
        for p in samples {
            for c in 0..<3 {
                let difference = Int(live[p * 4 + c]) - Int(empty[(p + offset) * 4 + c])
                histogram[c * 511 + 255 + difference] += 1
            }
        }
        let offsets = (0..<3).map { c in
            var remaining = (samples.count + 1) / 2
            for delta in -255...255 {
                remaining -= histogram[c * 511 + 255 + delta]
                if remaining <= 0 { return delta }
            }
            return 0
        }
        guard offsets.allSatisfy({ abs($0) <= 80 }) else { return nil }
        var channels = [Channel](repeating: Channel(), count: 3)
        for p in samples {
            for c in 0..<3 {
                let x = Int(empty[(p + offset) * 4 + c]), y = Int(live[p * 4 + c])
                if abs(y - x - offsets[c]) <= 40 { channels[c].include(x, y) }
            }
        }
        table = channels.indices.flatMap { channels[$0].response(offset: offsets[$0]) }
        var horizontal = Gradient(), vertical = Gradient()
        for p in samples {
            var delta = 0
            for c in 0..<3 {
                delta += Int(live[p * 4 + c]) - table[c * 256 + Int(empty[(p + offset) * 4 + c])]
            }
            guard abs(delta) <= 3 * 44 else { continue }
            horizontal.observe(delta / 3, at: p % frame.width, length: frame.width)
            vertical.observe(delta / 3, at: p / frame.width, length: frame.height)
        }
        columns = horizontal.correction(length: frame.width)
        rows = vertical.correction(length: frame.height)
    }

    func color(_ empty: [UInt8], at pixel: Int) -> SIMD3<Float> {
        let i = 4 * pixel
        return SIMD3(Float(table[Int(empty[i])]), Float(table[256 + Int(empty[i + 1])]),
                     Float(table[512 + Int(empty[i + 2])]))
    }

    func residual(_ live: [UInt8], at p: Int, empty: [UInt8], index: Int) -> Int {
        let i = p * 4, j = index * 4
        let light = columns[p % columns.count] + rows[p / columns.count]
        return max(abs(Int(live[i]) - table[Int(empty[j])] - light),
                   abs(Int(live[i + 1]) - table[256 + Int(empty[j + 1])] - light),
                   abs(Int(live[i + 2]) - table[512 + Int(empty[j + 2])] - light))
    }

    /// Use opposite outer quarters, keeping isolated foreground objects out of the slope estimate.
    private struct Gradient {
        var start = [Int]()
        var end = [Int]()

        mutating func observe(_ delta: Int, at coordinate: Int, length: Int) {
            if coordinate < length / 4 { start.append(delta) }
            if coordinate >= length * 3 / 4 { end.append(delta) }
        }

        func correction(length: Int) -> [Int] {
            guard min(start.count, end.count) >= 16 else { return Array(repeating: 0, count: length) }
            let slope = end.sorted()[end.count / 2] - start.sorted()[start.count / 2]
            guard abs(slope) >= 5 else { return Array(repeating: 0, count: length) }
            return (0..<length).map { (2 * $0 - length) * 2 * slope / (3 * length) }
        }
    }

    /// Fit gain only when the background spans a useful range. Flat walls use the median offset.
    private struct Channel {
        var n = 0, sx = 0, sy = 0, xx = 0, xy = 0

        mutating func include(_ x: Int, _ y: Int) {
            n += 1
            sx += x
            sy += y
            xx += x * x
            xy += x * y
        }

        func response(offset: Int) -> [Int] {
            let variance = n * xx - sx * sx
            var gain = 1.0, bias = Double(offset)
            if n >= 16, variance > n * n * 400 {
                gain = min(1.6, max(0.55, Double(n * xy - sx * sy) / Double(variance)))
                bias = (Double(sy) - gain * Double(sx)) / Double(n)
            }
            return (0..<256).map { min(255, max(0, Int((Double($0) * gain + bias).rounded()))) }
        }
    }
}
