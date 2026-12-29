import Foundation

/// Only signed light corrections are retained. The reference image and room identity never change.
struct RoomAdaptation: Equatable, Sendable, Codable {
    static let columns = 32, rows = 18
    static let tileSize = 16
    static let width = columns * tileSize, height = rows * tileSize
    static let count = columns * rows
    static let limit = 16
    private(set) var offsets = [Int8](repeating: 0, count: count)

    init() {}

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let bytes = try container.decode(Data.self)
        guard bytes.count == Self.count, bytes.allSatisfy({ abs(Int(Int8(bitPattern: $0))) <= Self.limit }) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid room corrections")
        }
        offsets = bytes.map(Int8.init(bitPattern:))
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(Data(offsets.map(UInt8.init(bitPattern:))))
    }

    /// Move at most two gray levels per observation, always relative to the clean reference.
    mutating func approach(_ target: Int, at tile: Int) {
        let current = Int(offsets[tile])
        let goal = min(Self.limit, max(-Self.limit, target))
        offsets[tile] = Int8(current + min(2, max(-2, goal - current)))
    }
}

enum RoomLearningStatus: Sendable {
    case waiting, learning, paused
}

struct RoomLearningReport: Sendable {
    let key: UUID
    let status: RoomLearningStatus
    let adaptation: RoomAdaptation
}
