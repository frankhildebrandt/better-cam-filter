/// Reject unsuitable shapes before expanding their scan lines into individual pixels.
struct AccessoryCandidate {
    let pixels: [Int]
    let material: UInt8
    let slender: Bool
    let touchesTop: Bool
    private let isBoom: Bool

    init?(_ region: PixelComponents.Region, width: Int, person: [UInt8], rgba: [UInt8]) {
        let count = person.count
        guard region.count >= 4 else { return nil }
        let backrest = region.label == AccessoryMaterial.midtone
            && Self.isBackrest(region, width: width, person: person, rgba: rgba)
        material = backrest ? AccessoryMaterial.dark : region.label
        slender = Double(region.count) / Double(region.length) <= max(2, Double(width) * 0.014)
        switch material {
        case AccessoryMaterial.dark:
            guard region.count >= max(4, count / 500) || (region.length >= max(8, width / 25) && slender)
            else { return nil }
        case AccessoryMaterial.highlight:
            guard region.count <= max(4, count / 500), region.length <= max(3, width / 20) else { return nil }
        default:
            guard slender && (material != AccessoryMaterial.midtone || region.length <= width / 6) else { return nil }
        }
        let span = region.right - region.left + 1
        isBoom = material == AccessoryMaterial.dark && span >= width / 8
            && span >= 3 * (region.bottom - region.top + 1)
            && region.count <= span * max(5, width / 24)
        touchesTop = region.top < 2
        pixels = region.pixels
    }

    /// Gray furniture is easily confused with a wall. Require a tall, compact backrest
    /// reaching the lower frame and following one side of the person across many rows.
    private static func isBackrest(_ region: PixelComponents.Region, width: Int,
                                   person: [UInt8], rgba: [UInt8]) -> Bool {
        let height = person.count / width
        let span = region.right - region.left + 1, rise = region.bottom - region.top + 1
        guard region.top >= max(2, height / 10), region.bottom >= height * 7 / 8,
              region.left > 0, region.right < width - 1, rise >= height / 3,
              span >= width / 30, span <= width / 5, rise >= 2 * span,
              region.count * 2 >= span * rise else { return false }
        var left = Set<Int>(), right = Set<Int>()
        let gap = max(1, width / 100)
        for run in region.runs {
            let row = run.lowerBound / width
            let middle = run.lowerBound + run.count / 2
            guard person[middle] < 128, rgba[4 * middle + 1] <= 136 else { continue }
            let start = max(row * width, run.lowerBound - gap)
            let end = min((row + 1) * width, run.upperBound + gap)
            if person[start..<run.lowerBound].contains(where: { $0 > 200 }) { left.insert(row) }
            if person[run.upperBound..<end].contains(where: { $0 > 200 }) { right.insert(row) }
        }
        return max(left.count, right.count) >= max(4, height / 5)
    }

    /// A long, horizontal boom can also meet the shoulder, but never use the head as an anchor.
    func shoulderContact(person: [UInt8], rows: Range<Int>, width: Int, reach: Int) -> (pixel: Int, anchor: Int)? {
        guard isBoom else { return nil }
        var support = 0
        var closest: (pixel: Int, anchor: Int)?
        var gap = reach + 1
        for pixel in pixels where rows.contains(pixel / width) && person[pixel] < 128 {
            let x = pixel % width
            for distance in 1...reach {
                let left = x >= distance && person[pixel - distance] > 200
                guard left || (x + distance < width && person[pixel + distance] > 200) else { continue }
                if distance < gap {
                    closest = (pixel, left ? pixel - distance : pixel + distance)
                    gap = distance
                }
                support += 1
                break
            }
        }
        return support >= max(2, width / 100) ? closest : nil
    }
}
