import CoreImage
import CoreVideo
import Foundation
import os

/// Reads the face in the camera picture for a figure in HyprAvatar. Only a few numbers leave BetterCam, never a picture.
final class FaceFeed: @unchecked Sendable {
    private let server: StageServer<FaceClient>

    /// `accepts` checks who is at the other end of a socket. `onChange` tells whether a figure follows the face.
    init(accepts: @escaping @Sendable (Int32) -> Bool, onChange: @escaping @Sendable (Bool) -> Void) {
        let queue = DispatchQueue(label: "de.bettercam.face", qos: .userInitiated)
        server = StageServer(queue: queue, accepts: accepts, onChange: onChange) { FaceClient($0, queue: queue) }
    }

    func start(at socket: URL) throws { try server.start(at: socket) }
    func stop() { server.stop() }

    /// Read one camera frame. Without a figure, or while the last frame is still being read, it is skipped.
    func read(_ input: CVPixelBuffer, at time: Double, permit: PrivacyOutputGate.Permit = .unrestricted) {
        guard !permit.coversCamera else { return }
        server.client?.read(CIImage(cvPixelBuffer: input), at: time, permit: permit)
    }
}

/// A figure that follows the face, with a memory of its own of how the person usually looks.
/// Everything except `isBusy` is confined to `queue`.
final class FaceClient: @unchecked Sendable {
    private let connection: StageConnection
    private let queue: DispatchQueue
    private let reader = FaceReader()
    private var tracker = FaceTracker()
    private var generation: UInt64?
    private let isBusy = OSAllocatedUnfairLock(initialState: false)
    private let logger = Logger(subsystem: "de.bettercam.app", category: "Face")

    init(_ connection: StageConnection, queue: DispatchQueue) {
        self.connection = connection
        self.queue = queue
    }

    func read(_ image: CIImage, at time: Double, permit: PrivacyOutputGate.Permit = .unrestricted) {
        guard isBusy.withLock({ busy in defer { busy = true }; return !busy }) else { return }
        let picture = Picture(image: image)
        queue.async { [self] in
            defer { isBusy.withLock { $0 = false } }
            guard permit.isCurrent else { return }
            if generation != permit.generation {
                generation = permit.generation
                tracker = FaceTracker()
            }
            autoreleasepool { follow(picture.image, at: time, permit: permit) }
        }
    }

    private func follow(_ image: CIImage, at time: Double, permit: PrivacyOutputGate.Permit) {
        do {
            guard let measure = try reader.measure(image), let movement = tracker.follow(measure, at: time) else { return }
            connection.write(try movement.line, permit: permit)
        } catch { logger.error("Face not read: \(error.localizedDescription, privacy: .public)") }
    }

    /// An image never changes, so another queue may read it.
    private struct Picture: @unchecked Sendable { let image: CIImage }
}
