import Foundation

/// Keep pre-reference profiles readable across saves until the user replaces their calibration.
struct LegacyRoomSignature: Codable, Equatable, Sendable {
    struct Part: Codable, Equatable, Sendable {
        let indices: [Int]
        let reference: Data
    }

    let width: Int
    let height: Int
    private let parts: [Part]
    var pixelCount: Int { parts.reduce(0) { $0 + $1.indices.count } }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        width = try values.decode(Int.self, forKey: .width)
        height = try values.decode(Int.self, forKey: .height)
        parts = try values.decode([Part].self, forKey: .parts)
        guard isValid else {
            throw DecodingError.dataCorruptedError(forKey: .parts, in: values, debugDescription: "Invalid room signature")
        }
    }

    var isValid: Bool {
        guard (1...1024).contains(width), (1...1024).contains(height),
              !parts.isEmpty, pixelCount <= width * height / 3 else { return false }
        var used = [Bool](repeating: false, count: width * height)
        for part in parts {
            guard part.indices.count >= 4, part.reference.count == part.indices.count * 4 else { return false }
            for pixel in part.indices {
                guard used.indices.contains(pixel), !used[pixel] else { return false }
                used[pixel] = true
            }
        }
        return true
    }
}
