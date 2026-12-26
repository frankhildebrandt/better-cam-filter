import Foundation

/// Cuts a stream of bytes from HyprAvatar into packets, wherever the bytes were divided.
struct StagePacketParser {
    /// More than any single picture needs. A larger length can only be a mistake.
    static let limit = 16 << 20
    private static let head = 5

    private var rest = Data()

    /// Nil if the bytes cannot come from a stage. Nothing after them could be read any more.
    mutating func read(_ data: Data) -> [StagePacket]? {
        rest.append(data)
        var packets: [StagePacket] = []
        while rest.count >= Self.head {
            let length = rest.prefix(4).reduce(0) { $0 << 8 | Int($1) }
            guard length <= Self.limit else { return nil }
            guard rest.count >= Self.head + length else { break }
            let payload = Data(rest.dropFirst(Self.head).prefix(length))
            guard let packet = StagePacket(kind: rest[rest.startIndex + 4], payload: payload) else { return nil }
            packets.append(packet)
            rest = Data(rest.dropFirst(Self.head + length))
        }
        return packets
    }
}
