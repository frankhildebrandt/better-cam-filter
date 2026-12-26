import Foundation
import os

/// Serves one HyprAvatar at a time on a local socket. An open connection is also the demand for the camera.
/// `queue` confines the listener and the change of clients; `client` may be read from anywhere.
final class StageServer<Client: Sendable>: @unchecked Sendable {
    private struct Guest: @unchecked Sendable {
        let identity: UUID
        let connection: StageConnection
        let client: Client
    }

    let queue: DispatchQueue
    private let accepts: @Sendable (Int32) -> Bool
    private let onChange: @Sendable (Bool) -> Void
    private let makeClient: @Sendable (StageConnection) throws -> Client
    private let onData: (@Sendable (Client, Data) -> Bool)?
    private let guest = OSAllocatedUnfairLock<Guest?>(initialState: nil)
    private let logger = Logger(subsystem: "de.bettercam.app", category: "Stage")
    private var listener: StageListener?

    /// `accepts` checks who is at the other end of a socket. `onChange` tells whether somebody is connected.
    /// Without `onData` a client that sends something is disconnected.
    init(queue: DispatchQueue, accepts: @escaping @Sendable (Int32) -> Bool,
         onChange: @escaping @Sendable (Bool) -> Void,
         makeClient: @escaping @Sendable (StageConnection) throws -> Client,
         onData: (@Sendable (Client, Data) -> Bool)? = nil) {
        self.queue = queue
        self.accepts = accepts
        self.onChange = onChange
        self.makeClient = makeClient
        self.onData = onData
    }

    var client: Client? { guest.withLock { $0?.client } }

    func start(at socket: URL) throws {
        try queue.sync {
            guard listener?.isListening(at: socket) != true else { return }
            listener = try StageListener(socket, queue: queue) { [weak self] descriptor in
                guard let self else { Darwin.close(descriptor); return }
                self.connect(descriptor)
            }
        }
    }

    func stop() {
        queue.sync {
            listener = nil
            if let current = guest.withLock({ $0 }) {
                current.connection.close()
                // Invalidate immediately. The reader's cancellation handler runs later.
                ended(current.identity)
            }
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
        let connection = StageConnection(descriptor, queue: queue, onData: reading(for: identity)) { [weak self] in
            self?.ended(identity)
        }
        do {
            let next = Guest(identity: identity, connection: connection, client: try makeClient(connection))
            let last = guest.withLock { guest in
                defer { guest = next }
                return guest
            }
            last?.connection.close()
            onChange(true)
        } catch {
            logger.error("Stage client failed: \(error.localizedDescription, privacy: .public)")
            connection.close()
        }
    }

    /// Passes on what this guest sends, as long as no newer one has replaced it.
    private func reading(for identity: UUID) -> (@Sendable (Data) -> Bool)? {
        guard let onData else { return nil }
        return { [weak self] data in
            guard let current = self?.guest.withLock({ $0 }), current.identity == identity else { return false }
            return onData(current.client, data)
        }
    }

    private func ended(_ identity: UUID) {
        let isCurrent = guest.withLock { guest in
            guard guest?.identity == identity else { return false }
            guest = nil
            return true
        }
        if isCurrent { onChange(false) }
    }
}
