import simd

/// Compare in live coordinates. Neither the camera output nor the stored reference is transformed.
struct RoomAlignment {
    static let enter = 34
    static let hold = 21
    let translation: RoomTranslation
    let agreement: Double
    private let lighting: RoomLighting
    private let width: Int

    init?(_ frame: AccessorySamples, reference: RoomReference) {
        guard let translation = RoomTranslation(frame, reference: reference) else { return nil }
        self.translation = translation
        width = frame.width
        let step = max(1, frame.width / 80)
        var samples = [Int]()
        for y in stride(from: translation.overlapY.lowerBound, to: translation.overlapY.upperBound, by: step) {
            for x in stride(from: translation.overlapX.lowerBound, to: translation.overlapX.upperBound, by: step) {
                let p = y * frame.width + x
                if frame.alpha[p] < 32 { samples.append(p) }
            }
        }
        guard samples.count >= max(16, frame.alpha.count / (step * step * 5)),
              let lighting = RoomLighting(frame, reference: reference, offset: translation.offset, samples: samples)
        else { return nil }
        self.lighting = lighting
        let matches = samples.count { p in
            lighting.residual(frame.rgba, at: p, empty: reference.rgba, index: p + translation.offset) <= 24
        }
        agreement = Double(matches) / Double(samples.count)
    }

    /// The caller supplies a live pixel inside the overlapping rectangle.
    func residual(_ pixel: Int, empty: [UInt8], live: [UInt8]) -> Int {
        lighting.residual(live, at: pixel, empty: empty, index: pixel + translation.offset)
    }

    /// Learn only weak luminance differences where all three channels agree on the direction.
    func backgroundLight(_ pixel: Int, empty: [UInt8], live: [UInt8]) -> Int? {
        let change = colorChange(pixel, empty: empty, live: live)
        guard abs(change).max() < Float(Self.hold), change.max() - change.min() <= 8 else { return nil }
        return Int((change.x + change.y + change.z) / 3)
    }

    private func colorChange(_ pixel: Int, empty: [UInt8], live: [UInt8]) -> SIMD3<Float> {
        let i = pixel * 4
        let liveColor = SIMD3<Float>(Float(live[i]), Float(live[i + 1]), Float(live[i + 2]))
        let light = Float(lighting.columns[pixel % width] + lighting.rows[pixel / width])
        return liveColor - light - lighting.color(empty, at: pixel + translation.offset)
    }

    /// A subpixel shift mixes neighboring background colors at sharp edges. Only inspect the
    /// neighborhood for significant changes. All three channels must fit the same color mixture.
    func difference(_ pixel: Int, empty: [UInt8], live: [UInt8], adaptation: RoomAdaptation? = nil) -> Int {
        let x = pixel % width, y = pixel / width
        guard translation.overlapX.contains(x), translation.overlapY.contains(y) else { return 0 }
        let delta = residual(pixel, empty: empty, live: live)
        guard delta >= Self.hold else { return delta }
        let column = x + translation.x, row = y + translation.y
        let height = empty.count / (4 * width)
        let center = lighting.color(empty, at: pixel + translation.offset)
        let change = colorChange(pixel, empty: empty, live: live)
        var remaining = Float(delta)
        if let adaptation, width == RoomAdaptation.width, height == RoomAdaptation.height {
            let tile = row / RoomAdaptation.tileSize * RoomAdaptation.columns + column / RoomAdaptation.tileSize
            let local = Float(adaptation.offsets[tile])
            remaining = min(remaining, abs(change - local).max())
            if remaining < Float(Self.hold) { return Int(remaining) }
        }
        for v in max(0, row - 1)...min(height - 1, row + 1) {
            for u in max(0, column - 1)...min(width - 1, column + 1) {
                let edge = lighting.color(empty, at: v * width + u) - center
                let projection = simd_dot(change, edge)
                guard projection > 0 else { continue }
                let fraction = min(1, projection / simd_length_squared(edge))
                remaining = min(remaining, abs(change - fraction * edge).max())
                if remaining < Float(Self.hold) { return Int(remaining) }
            }
        }
        return Int(remaining)
    }
}
