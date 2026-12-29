import Foundation

/// An opaque, camera-aligned sample of the empty room, in the same row order as AccessorySamples.
struct RoomReference: Equatable, Sendable, Codable {
    let width: Int
    let height: Int
    let rgba: [UInt8]

    init?(width: Int, height: Int, rgba: [UInt8]) {
        self.width = width
        self.height = height
        self.rgba = rgba
        guard isValid else { return nil }
    }

    var isValid: Bool {
        (1...512).contains(width) && (1...512).contains(height) && rgba.count == width * height * 4
            && stride(from: 3, to: rgba.count, by: 4).allSatisfy { rgba[$0] == 255 }
    }

    var fingerprint: RoomFingerprint? {
        RoomFingerprint(AccessorySamples(rgba: rgba, alpha: Array(repeating: 0, count: width * height),
                                         width: width, height: height))
    }

    private enum CodingKeys: String, CodingKey { case width, height, rgb }

    /// Store the three color channels in one binary value. The fourth channel is always opaque.
    func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(width, forKey: .width)
        try values.encode(height, forKey: .height)
        var rgb = [UInt8](repeating: 0, count: width * height * 3)
        for pixel in 0..<(width * height) {
            for channel in 0..<3 { rgb[pixel * 3 + channel] = rgba[pixel * 4 + channel] }
        }
        try values.encode(Data(rgb), forKey: .rgb)
    }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        width = try values.decode(Int.self, forKey: .width)
        height = try values.decode(Int.self, forKey: .height)
        guard (1...512).contains(width), (1...512).contains(height) else {
            throw DecodingError.dataCorruptedError(forKey: .width, in: values, debugDescription: "Invalid room dimensions")
        }
        let data = try values.decode(Data.self, forKey: .rgb)
        guard data.count == width * height * 3 else {
            throw DecodingError.dataCorruptedError(forKey: .rgb, in: values, debugDescription: "Invalid room pixels")
        }
        let rgb = [UInt8](data)
        var pixels = [UInt8](repeating: 255, count: width * height * 4)
        for pixel in 0..<(width * height) {
            for channel in 0..<3 { pixels[pixel * 4 + channel] = rgb[pixel * 3 + channel] }
        }
        rgba = pixels
    }
}

/// Average in the coordinates of the first frame. A disturbed capture invalidates the whole attempt.
struct RoomReferenceLearning {
    private var anchor: RoomReference?
    private var samples = 0
    private var rejected = false
    private var channels = [Channel]()

    /// Tolerate isolated Vision noise up to half a percent of the frame.
    static func containsPerson(_ frame: AccessorySamples) -> Bool {
        frame.alpha.count(where: { $0 >= 96 }) > frame.alpha.count / 200
    }

    mutating func observe(_ frame: AccessorySamples) {
        guard !rejected, samples < 255 else { return }
        guard frame.isRoomSample, !Self.containsPerson(frame) else {
            rejected = true
            return
        }
        guard let anchor else {
            self.anchor = RoomReference(width: frame.width, height: frame.height, rgba: frame.rgba)
            guard self.anchor != nil else { rejected = true; return }
            channels = frame.rgba.map(Channel.init)
            samples = 1
            return
        }
        guard let alignment = RoomAlignment(frame, reference: anchor) else { rejected = true; return }
        accumulate(frame, alignedBy: alignment, to: anchor)
        samples += 1
    }

    /// A residual explained by an adjacent edge indicates fractional jitter. Exclude it from the
    /// average to avoid blurring the edge, and count only unexplained changes as motion.
    private mutating func accumulate(_ frame: AccessorySamples, alignedBy alignment: RoomAlignment,
                                     to anchor: RoomReference) {
        let shift = alignment.translation
        var moving = 0
        for y in shift.overlapY {
            for x in shift.overlapX {
                let pixel = y * frame.width + x
                let residual = alignment.residual(pixel, empty: anchor.rgba, live: frame.rgba)
                if residual >= RoomAlignment.hold {
                    let adjusted = alignment.difference(pixel, empty: anchor.rgba, live: frame.rgba)
                    if adjusted >= RoomAlignment.enter { moving += 1 }
                    if adjusted < residual { continue }
                }
                let destination = (pixel + shift.offset) * 4
                for channel in 0..<3 {
                    channels[destination + channel].add(frame.rgba[pixel * 4 + channel])
                }
            }
        }
        if moving > shift.overlapX.count * shift.overlapY.count / 50 { rejected = true }
    }

    func reference() -> RoomReference? {
        guard !rejected, samples >= 12, let anchor else { return nil }
        return RoomReference(width: anchor.width, height: anchor.height, rgba: channels.map(\.trimmedMean))
    }

    /// Trim sensor spikes. At the image border and on shifted edges, only overlapping samples count.
    private struct Channel {
        private var low, high: UInt8
        private var total: UInt16
        private var count: UInt8 = 1

        init(_ first: UInt8) {
            low = first
            high = first
            total = UInt16(first)
        }

        mutating func add(_ value: UInt8) {
            low = min(low, value)
            high = max(high, value)
            total += UInt16(value)
            count += 1
        }

        var trimmedMean: UInt8 {
            let count = Int(self.count)
            guard count > 2 else { return UInt8(Int(total) / count) }
            let sum = Int(total) - Int(low) - Int(high)
            return UInt8((sum + (count - 2) / 2) / (count - 2))
        }
    }
}
