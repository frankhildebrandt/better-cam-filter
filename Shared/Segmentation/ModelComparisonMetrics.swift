import Foundation

/// A reference-free estimate. Sharp, well-aligned boundaries can still surround the wrong object.
struct ModelComparisonMetrics: Sendable {
    let frames: Int
    let usableFrames: Int
    let quality: Double
    let flicker: Double?
    let framesPerSecond: Double
    let latencyMilliseconds: Double

    /// A fast all-black mask or a clip without stable pixels cannot win a comparison.
    func score(targetFrameRate: Int) -> Double? {
        guard frames >= 3, usableFrames * 2 >= frames, let flicker, targetFrameRate > 0 else { return nil }
        let stability = max(0, 1 - flicker / 5)
        let speed = min(1, framesPerSecond / Double(targetFrameRate))
        // Quality already includes zeroes for unusable masks. Give those frames no other points either.
        let coverage = Double(usableFrames) / Double(frames)
        return 0.5 * quality + coverage * (30 * stability + 20 * speed)
    }

    /// Retains only one previous thumbnail, regardless of the video length.
    struct Accumulator {
        private var previous: (time: Double, colors: [UInt8], mask: [UInt8], usable: Bool)?
        private var times: [Double] = []
        private var usable = 0
        private var qualitySum = 0.0
        private var maskChange = 0
        private var stationaryCount = 0

        /// Compare the same sampling grid in the source and final alpha mask.
        mutating func record(colors: [UInt8], mask: [UInt8], width: Int, at time: Double,
                             milliseconds: Double) throws {
            guard width > 0, !mask.isEmpty, mask.count.isMultiple(of: width),
                  colors.count.isMultiple(of: 4), colors.count / 4 == mask.count,
                  milliseconds.isFinite, milliseconds > 0, time.isFinite else {
                throw ModelComparisonError.invalidSample
            }
            times.append(milliseconds)
            var opaque = 0, transparent = 0, certainty = 0, edges = 0, aligned = 0
            var stationary = 0, change = 0
            let last = previous.flatMap { sample in
                sample.usable && time > sample.time && time - sample.time <= 0.2 && sample.mask.count == mask.count ? sample : nil
            }

            func contrast(_ first: [UInt8], _ a: Int, _ second: [UInt8], _ b: Int) -> Int {
                let x = a * 4, y = b * 4
                return max(abs(Int(first[x]) - Int(second[y])),
                           abs(Int(first[x + 1]) - Int(second[y + 1])),
                           abs(Int(first[x + 2]) - Int(second[y + 2])))
            }
            func inspectEdge(_ a: Int, _ b: Int) {
                guard (mask[a] >= 128) != (mask[b] >= 128) else { return }
                edges += 1
                if contrast(colors, a, colors, b) >= 16 { aligned += 1 }
            }

            for pixel in mask.indices {
                let alpha = Int(mask[pixel])
                if alpha >= 192 { opaque += 1 }
                if alpha < 64 { transparent += 1 }
                certainty += abs(2 * alpha - 255)
                if pixel >= width { inspectEdge(pixel, pixel - width) }
                if pixel % width != 0 { inspectEdge(pixel, pixel - 1) }
                if let last, contrast(colors, pixel, last.colors, pixel) <= 12 {
                    stationary += 1
                    change += abs(alpha - Int(last.mask[pixel]))
                }
            }

            // Require at least 2% clear foreground and background. A missing subject counts as zero.
            let isUsable = min(opaque, transparent) * 50 >= mask.count && edges > 0
            if isUsable {
                usable += 1
                qualitySum += 50 * (Double(certainty) / (255 * Double(mask.count)) + Double(aligned) / Double(edges))
                stationaryCount += stationary
                maskChange += change
            }
            // An unusable mask breaks the sequence, even if the next frame arrives within 0.2 seconds.
            previous = (time, colors, mask, isUsable)
        }

        func finish() throws -> ModelComparisonMetrics {
            guard let previous, !times.isEmpty else { throw ModelComparisonError.invalidSample }
            let ordered = times.sorted()
            let median = (ordered[(ordered.count - 1) / 2] + ordered[ordered.count / 2]) / 2
            // A handful of coincidentally similar pixels cannot establish temporal stability.
            let hasStableArea = stationaryCount * 10 >= previous.mask.count * (times.count - 1)
            let flicker = hasStableArea && stationaryCount > 0
                ? 100 * Double(maskChange) / (255 * Double(stationaryCount)) : nil
            return ModelComparisonMetrics(frames: times.count, usableFrames: usable,
                                          quality: qualitySum / Double(times.count), flicker: flicker,
                                          framesPerSecond: Double(times.count) * 1000 / times.reduce(0, +),
                                          latencyMilliseconds: median)
        }
    }
}
