import Darwin
import Foundation

/// The socket of a connected stage. It is confined to `queue` and owns its descriptor.
final class StageConnection {
    private let descriptor: Int32
    private let reader: DispatchSourceRead

    /// `onData` receives on `queue` what the stage sends, and false ends the connection. Without it the stage may
    /// only listen. `onEnd` runs once on `queue` after the stage has gone or `close()` was called.
    init(_ descriptor: Int32, queue: DispatchQueue, onData: (@Sendable (Data) -> Bool)? = nil,
         onEnd: @escaping @Sendable () -> Void) {
        self.descriptor = descriptor
        var enabled: Int32 = 1
        setsockopt(descriptor, SOL_SOCKET, SO_NOSIGPIPE, &enabled, socklen_t(MemoryLayout.size(ofValue: enabled)))
        reader = DispatchSource.makeReadSource(fileDescriptor: descriptor, queue: queue)
        reader.setEventHandler { [reader] in
            var data = Data(count: onData == nil ? 1 : 1 << 18)
            let count = data.withUnsafeMutableBytes { Darwin.recv(descriptor, $0.baseAddress, $0.count, MSG_DONTWAIT) }
            if count < 0, errno == EINTR || errno == EAGAIN { return }
            guard count > 0, let onData, onData(data.prefix(count)) else { return reader.cancel() }
        }
        reader.setCancelHandler {
            Darwin.close(descriptor)
            onEnd()
        }
        reader.activate()
    }

    /// Write everything or end the connection, because half a packet would make all later ones unreadable.
    @discardableResult
    func write(_ data: Data, permit: PrivacyOutputGate.Permit = .unrestricted) -> Bool {
        guard !reader.isCancelled else { return false }
        return data.withUnsafeBytes { bytes in
            var offset = 0
            while offset < bytes.count {
                // Never wait for a slow client while holding the camera's privacy lock.
                let result = permit.commit {
                    let written = Darwin.send(descriptor, bytes.baseAddress! + offset, bytes.count - offset, MSG_DONTWAIT)
                    return (written, errno)
                }
                guard let (count, code) = result else {
                    if offset > 0 { close() }
                    return false
                }
                if count < 0, code == EINTR { continue }
                if count < 0, code == EAGAIN {
                    var writable = pollfd(fd: descriptor, events: Int16(POLLOUT), revents: 0)
                    let ready = Darwin.poll(&writable, 1, 1000)
                    if ready < 0 && errno == EINTR { continue }
                    if ready > 0 && writable.revents & Int16(POLLOUT) != 0 { continue }
                }
                guard count > 0 else { close(); return false }
                offset += count
            }
            return true
        }
    }

    func close() { reader.cancel() }

    deinit { reader.cancel() }
}
