import CoreImage
import CoreMedia
import Foundation

/// Sends the cut-out person to HyprAvatar as long as its live figure is on the stage.
/// Frames arrive on the composition queue.
final class StageFeed: @unchecked Sendable {
    private let server: StageServer<StageClient>
    /// Belongs to the composition queue.
    private var pool: CVPixelBufferPool?

    /// `accepts` checks who is at the other end of a socket. `onChange` tells whether a stage is watching.
    init(accepts: @escaping @Sendable (Int32) -> Bool, onChange: @escaping @Sendable (Bool) -> Void) {
        let queue = DispatchQueue(label: "de.bettercam.stage", qos: .userInitiated)
        server = StageServer(queue: queue, accepts: accepts, onChange: onChange) {
            try StageClient($0, queue: queue)
        }
    }

    func start(at socket: URL) throws { try server.start(at: socket) }
    func stop() { server.stop() }

    /// Pack and send one frame. Without a stage, or while it is busy, the frame is skipped.
    func send(_ foreground: CIImage, mask: CIImage, at time: CMTime, using context: CIContext,
              permit: PrivacyOutputGate.Permit = .unrestricted) throws {
        guard permit.isCurrent, let client = server.client, client.reserve() else { return }
        do {
            let buffer = try makeBuffer()
            context.render(StagePicture.pack(foreground, mask: mask), to: buffer, bounds: StagePicture.bounds,
                           colorSpace: StagePicture.colorSpace)
            client.send(buffer, at: time, permit: permit)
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
