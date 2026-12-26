import Darwin
import Foundation

/// Accepts connections on a local socket that only the user can reach.
final class StageListener {
    /// Only remove the socket we saw. Its pathname can be reused before shutdown.
    private struct SocketFile: Equatable {
        let path: String
        let device: dev_t
        let inode: ino_t

        init?(_ path: String) {
            var info = stat()
            guard lstat(path, &info) == 0, info.st_mode & S_IFMT == S_IFSOCK else { return nil }
            self.path = path
            device = info.st_dev
            inode = info.st_ino
        }

        func removeIfCurrent() {
            if SocketFile(path) == self { unlink(path) }
        }
    }

    private let file: SocketFile
    private let source: DispatchSourceRead

    func isListening(at socket: URL) -> Bool { SocketFile(socket.path) == file }

    /// `onConnect` runs on `queue` and owns the descriptor that it receives.
    init(_ socket: URL, queue: DispatchQueue, onConnect: @escaping @Sendable (Int32) -> Void) throws {
        let (descriptor, file) = try Self.listen(at: socket.path)
        self.file = file
        source = DispatchSource.makeReadSource(fileDescriptor: descriptor, queue: queue)
        source.setEventHandler {
            let client = Darwin.accept(descriptor, nil, nil)
            if client >= 0 { onConnect(client) }
        }
        source.setCancelHandler { Darwin.close(descriptor) }
        source.activate()
    }

    /// An earlier run may have left its socket behind.
    private static func listen(at path: String) throws -> (Int32, SocketFile) {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        guard path.utf8.count < MemoryLayout.size(ofValue: address.sun_path) else { throw POSIXError(.ENAMETOOLONG) }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: path.utf8) }
        let length = socklen_t(MemoryLayout<sockaddr_un>.size)
        return try withUnsafePointer(to: &address) {
            try $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { address in
                if let previous = SocketFile(path) {
                    // A datagram probe cannot open a stream or trigger camera demand. Darwin
                    // returns EPROTOTYPE for a live stream and ECONNREFUSED for a stale socket.
                    let probe = socket(AF_UNIX, SOCK_DGRAM, 0)
                    guard probe >= 0 else { throw lastError }
                    defer { Darwin.close(probe) }
                    guard Darwin.connect(probe, address, length) < 0, errno == ECONNREFUSED else {
                        throw POSIXError(.EADDRINUSE)
                    }
                    previous.removeIfCurrent()
                }
                let descriptor = socket(AF_UNIX, SOCK_STREAM, 0)
                guard descriptor >= 0 else { throw lastError }
                guard Darwin.bind(descriptor, address, length) == 0, let file = SocketFile(path) else {
                    defer { Darwin.close(descriptor) }
                    throw lastError
                }
                guard chmod(path, 0o600) == 0, Darwin.listen(descriptor, 4) == 0 else {
                    defer { Darwin.close(descriptor); file.removeIfCurrent() }
                    throw lastError
                }
                return (descriptor, file)
            }
        }
    }

    private static var lastError: POSIXError { POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }

    deinit {
        source.cancel()
        file.removeIfCurrent()
    }
}
