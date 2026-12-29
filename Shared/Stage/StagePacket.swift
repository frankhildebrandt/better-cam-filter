import Foundation

/// One message to or from the HyprAvatar stage. The length of the payload comes first in network byte order, then the kind.
enum StagePacket: Equatable {
    /// The decoder setup (avcC) of all following frames.
    case setup(Data)
    case frame(Data, isKey: Bool)

    init?(kind: UInt8, payload: Data) {
        switch kind {
        case 0: self = .frame(payload, isKey: false)
        case 1: self = .frame(payload, isKey: true)
        case 2: self = .setup(payload)
        default: return nil
        }
    }

    private var kind: UInt8 {
        switch self {
        case .frame(_, isKey: false): 0
        case .frame(_, isKey: true): 1
        case .setup: 2
        }
    }

    private var payload: Data {
        switch self {
        case .setup(let data), .frame(let data, _): data
        }
    }

    var encoded: Data {
        var length = UInt32(payload.count).bigEndian
        return Data(bytes: &length, count: 4) + [kind] + payload
    }
}
