import CoreVideo
import Foundation
import os

/// Receives what a HyprAvatar stage shows. HyprAvatar draws only while this is listening.
final class StageReceiver: Sendable {
    private let server: StageServer<StageViewer>

    /// `accepts` checks who is at the other end of a socket. `onPicture` runs on `queue`.
    init(queue: DispatchQueue, frameRate: Int32, accepts: @escaping @Sendable (Int32) -> Bool,
         onPicture: @escaping @Sendable (CVPixelBuffer) -> Void, onChange: @escaping @Sendable (Bool) -> Void) {
        server = StageServer(queue: queue, accepts: accepts, onChange: onChange, makeClient: { connection in
            guard connection.write(Data([UInt8(clamping: frameRate)])) else { throw POSIXError(.EPIPE) }
            return StageViewer(onPicture: onPicture)
        }, onData: { $0.receive($1) })
    }

    func start(at socket: URL) throws { try server.start(at: socket) }
    func stop() { server.stop() }
}

/// One connected stage. It is confined to the queue of its receiver.
final class StageViewer: @unchecked Sendable {
    private let onPicture: (CVPixelBuffer) -> Void
    private let decoder = StageDecoder()
    private var parser = StagePacketParser()
    private let logger = Logger(subsystem: "de.bettercam.app", category: "Stage")

    init(onPicture: @escaping (CVPixelBuffer) -> Void) { self.onPicture = onPicture }

    /// False ends the connection. HyprAvatar comes back and begins with a picture that stands for itself.
    func receive(_ data: Data) -> Bool {
        guard let packets = parser.read(data) else { return false }
        do {
            // After a delay several pictures arrive at once. Only the newest one is worth showing.
            var latest: CVPixelBuffer?
            for packet in packets {
                switch packet {
                case .setup(let setup): try decoder.configure(setup)
                case .frame(let frame, _): latest = try decoder.decode(frame) ?? latest
                }
            }
            if let latest { onPicture(latest) }
            return true
        } catch {
            logger.error("Stage picture not decoded: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }
}
