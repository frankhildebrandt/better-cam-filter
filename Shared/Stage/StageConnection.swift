import Darwin
import Foundation

/// The socket of a connected stage. It is confined to `queue` and owns its descriptor.
final class StageConnection {
    private let descriptor: Int32
    private let reader: DispatchSourceRead

    /// `onEnd` runs once on `queue` after the stage has gone or `close()` was called.
    init(_ descriptor: Int32, queue: DispatchQueue, onEnd: @escaping @Sendable () -> Void) {
        self.descriptor = descriptor
        var enabled: Int32 = 1
        var patience = timeval(tv_sec: 1, tv_usec: 0)
        setsockopt(descriptor, SOL_SOCKET, SO_NOSIGPIPE, &enabled, socklen_t(MemoryLayout.size(ofValue: enabled)))
        setsockopt(descriptor, SOL_SOCKET, SO_SNDTIMEO, &patience, socklen_t(MemoryLayout.size(ofValue: patience)))
        reader = DispatchSource.makeReadSource(fileDescriptor: descriptor, queue: queue)
        reader.setEventHandler { [reader] in
            // The stage never sends anything, so readable data can only be its end or a mistake.
            var byte: UInt8 = 0
            let count = Darwin.read(descriptor, &byte, 1)
            if count == 0 || (count < 0 && errno != EINTR) { reader.cancel() }
        }
        reader.setCancelHandler {
            Darwin.close(descriptor)
            onEnd()
        }
        reader.activate()
    }

    /// Write everything or end the connection, because half a packet would make all later ones unreadable.
    func write(_ data: Data) {
        guard !reader.isCancelled else { return }
        let isComplete = data.withUnsafeBytes { bytes in
            var offset = 0
            while offset < bytes.count {
                let count = Darwin.write(descriptor, bytes.baseAddress! + offset, bytes.count - offset)
                if count < 0, errno == EINTR { continue }
                guard count > 0 else { return false }
                offset += count
            }
            return true
        }
        if !isComplete { close() }
    }

    func close() { reader.cancel() }
}
