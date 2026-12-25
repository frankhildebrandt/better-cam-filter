import Darwin
import Foundation

/// Accepts connections on a local socket that only the user can reach.
final class StageListener {
    private let path: String
    private let source: DispatchSourceRead

    /// `onConnect` runs on `queue` and owns the descriptor that it receives.
    init(_ socket: URL, queue: DispatchQueue, onConnect: @escaping @Sendable (Int32) -> Void) throws {
        path = socket.path
        let descriptor = try Self.listen(at: path)
        source = DispatchSource.makeReadSource(fileDescriptor: descriptor, queue: queue)
        source.setEventHandler {
            let client = Darwin.accept(descriptor, nil, nil)
            if client >= 0 { onConnect(client) }
        }
        source.setCancelHandler { Darwin.close(descriptor) }
        source.activate()
    }

    /// An earlier run may have left its socket behind.
    private static func listen(at path: String) throws -> Int32 {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        guard path.utf8.count < MemoryLayout.size(ofValue: address.sun_path) else { throw POSIXError(.ENAMETOOLONG) }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: path.utf8) }
        let descriptor = socket(AF_UNIX, SOCK_STREAM, 0)
        guard descriptor >= 0 else { throw lastError }
        unlink(path)
        let isBound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.bind(descriptor, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard isBound == 0, chmod(path, 0o600) == 0, Darwin.listen(descriptor, 4) == 0 else {
            defer { Darwin.close(descriptor) }
            throw lastError
        }
        return descriptor
    }

    private static var lastError: POSIXError { POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }

    deinit {
        source.cancel()
        unlink(path)
    }
}
