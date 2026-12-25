import CoreImage
import CoreMedia
import Foundation
import os

/// Sends the cut-out person to HyprAvatar as long as its live figure is on the stage.
/// `queue` confines the listener and the change of clients; frames arrive on the composition queue.
final class StageFeed: @unchecked Sendable {
    private let queue = DispatchQueue(label: "de.bettercam.stage", qos: .userInitiated)
    private let accepts: @Sendable (Int32) -> Bool
    private let onChange: @Sendable (Bool) -> Void
    private let client = OSAllocatedUnfairLock<StageClient?>(initialState: nil)
    private let logger = Logger(subsystem: "de.bettercam.app", category: "Stage")
    private var listener: StageListener?
    /// Belongs to the composition queue.
    private var pool: CVPixelBufferPool?

    /// `accepts` checks who is at the other end of a socket. `onChange` tells whether a stage is watching.
    init(accepts: @escaping @Sendable (Int32) -> Bool, onChange: @escaping @Sendable (Bool) -> Void) {
        self.accepts = accepts
        self.onChange = onChange
    }

    func start(at socket: URL) throws {
        try queue.sync {
            listener = try StageListener(socket, queue: queue) { [weak self] in self?.connect($0) }
        }
    }

    func stop() {
        queue.sync {
            listener = nil
            client.withLock { $0 }?.close()
        }
    }

    /// A newer connection replaces the last one, for example after the stage has reloaded.
    private func connect(_ descriptor: Int32) {
        guard accepts(descriptor) else {
            logger.error("Rejected a stage client without the expected signature")
            Darwin.close(descriptor)
            return
        }
        let identity = UUID()
        let connection = StageConnection(descriptor, queue: queue) { [weak self] in self?.ended(identity) }
        do {
            let next = try StageClient(connection, identity: identity, queue: queue)
            let last = client.withLock { client in
                defer { client = next }
                return client
            }
            last?.close()
            onChange(true)
        } catch {
            logger.error("Stage encoder failed: \(error.localizedDescription, privacy: .public)")
            connection.close()
        }
    }

    private func ended(_ identity: UUID) {
        let isCurrent = client.withLock { client in
            guard client?.identity == identity else { return false }
            client = nil
            return true
        }
        if isCurrent { onChange(false) }
    }

    /// Pack and send one frame. Without a stage, or while it is busy, the frame is skipped.
    func send(_ foreground: CIImage, mask: CIImage, at time: CMTime, using context: CIContext) throws {
        guard let client = client.withLock({ $0 }), client.reserve() else { return }
        do {
            let buffer = try makeBuffer()
            context.render(StagePicture.pack(foreground, mask: mask), to: buffer, bounds: StagePicture.bounds,
                           colorSpace: StagePicture.colorSpace)
            client.send(buffer, at: time)
        } catch {
            client.release()
            throw error
        }
    }

    private func makeBuffer() throws -> CVPixelBuffer {
        let pool = try pool ?? VideoBuffers.makePool(width: Int(StagePicture.bounds.width),
                                                     height: Int(StagePicture.bounds.height))
        self.pool = pool
        return try VideoBuffers.makePixelBuffer(from: pool)
    }
}
