import CoreMedia
import CoreVideo
import Foundation
import os

/// The composition queue submits frames. The stage queue delivers encoded packets.
final class StageClient: @unchecked Sendable {
    /// Later frames are dropped before compression, so a slow stage never breaks the chain of delta frames.
    private static let limit = 2

    private let connection: StageConnection
    private let encoder: StageEncoder
    private let queue: DispatchQueue
    private let waiting = OSAllocatedUnfairLock(initialState: 0)
    private var setup: Data?
    private let keyGeneration = OSAllocatedUnfairLock<UInt64?>(initialState: nil)

    init(_ connection: StageConnection, queue: DispatchQueue) throws {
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
    func send(_ buffer: CVPixelBuffer, at time: CMTime, permit: PrivacyOutputGate.Permit) {
        guard permit.isCurrent else { release(); return }
        // Request another key frame if the encoder dropped the first one after a privacy change.
        let forceKeyFrame = keyGeneration.withLock { $0 != permit.generation }
        encoder.encode(buffer, at: time, forceKeyFrame: forceKeyFrame) { [weak self, queue] frame in
            queue.async { [weak self] in self?.deliver(frame, permit: permit) }
        }
    }

    private func deliver(_ frame: EncodedStageFrame?, permit: PrivacyOutputGate.Permit) {
        defer { release() }
        guard let frame, permit.isCurrent else { return }
        guard frame.isKey || keyGeneration.withLock({ $0 == permit.generation }) else { return }
        if frame.setup != setup {
            guard connection.write(StagePacket.setup(frame.setup).encoded, permit: permit) else { return }
            setup = frame.setup
        }
        if frame.isKey { keyGeneration.withLock { $0 = permit.generation } }
        connection.write(StagePacket.frame(frame.data, isKey: frame.isKey).encoded, permit: permit)
    }
}
