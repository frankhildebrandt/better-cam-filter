import CoreMedia
import CoreVideo
import Foundation
import os

/// One connected stage with an encoder of its own. Everything except `reserve()` is confined to `queue`.
final class StageClient: @unchecked Sendable {
    /// Later frames are dropped before compression, so a slow stage never breaks the chain of delta frames.
    private static let limit = 2

    let identity: UUID
    private let connection: StageConnection
    private let encoder: StageEncoder
    private let queue: DispatchQueue
    private let waiting = OSAllocatedUnfairLock(initialState: 0)
    private var setup: Data?

    init(_ connection: StageConnection, identity: UUID, queue: DispatchQueue) throws {
        self.identity = identity
        self.connection = connection
        self.queue = queue
        encoder = try StageEncoder()
    }

    /// Claim a place for one frame. False means that the stage is still busy with earlier ones.
    func reserve() -> Bool {
        waiting.withLock { count in
            guard count < Self.limit else { return false }
            count += 1
            return true
        }
    }

    /// Give back a claimed place without a frame.
    func release() { waiting.withLock { $0 -= 1 } }

    /// Compress and send a frame with a claimed place.
    func send(_ buffer: CVPixelBuffer, at time: CMTime) {
        encoder.encode(buffer, at: time) { [weak self, queue] frame in
            queue.async { [weak self] in self?.deliver(frame) }
        }
    }

    private func deliver(_ frame: EncodedStageFrame?) {
        defer { release() }
        guard let frame else { return }
        if frame.setup != setup {
            setup = frame.setup
            connection.write(StagePacket.setup(frame.setup).encoded)
        }
        connection.write(StagePacket.frame(frame.data, isKey: frame.isKey).encoded)
    }

    func close() { connection.close() }
}
