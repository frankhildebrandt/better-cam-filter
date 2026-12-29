import Dispatch
import os

/// Bounds the hand-over from the analysis queue to the composition queue to one waiting frame.
/// Each reservation gets a unique token, so frames queued before `invalidate()` can be recognized as stale.
final class FrameHandoff: Sendable {
    private struct State {
        var source: ObjectIdentifier?
        var nextToken: UInt64 = 0
        var waiting: UInt64?
    }

    private let state = OSAllocatedUnfairLock(initialState: State())

    /// Each capture session installs its own video output. A callback can outlive that session.
    func activate(_ source: AnyObject) {
        let id = ObjectIdentifier(source)
        state.withLock {
            $0.source = id
            $0.waiting = nil
        }
    }

    func accepts(_ source: AnyObject) -> Bool {
        let id = ObjectIdentifier(source)
        return state.withLock { $0.source == id }
    }

    /// Recheck the source when reserving, since capture may have restarted during face analysis.
    func reserve(for source: AnyObject) -> UInt64? {
        let id = ObjectIdentifier(source)
        return state.withLock { state in
            guard state.source == id, state.waiting == nil else { return nil }
            state.nextToken &+= 1
            state.waiting = state.nextToken
            return state.nextToken
        }
    }

    /// Start composing a reserved frame. False for stale or already started frames, which must be skipped.
    func begin(_ token: UInt64) -> Bool {
        state.withLock { state in
            guard state.waiting == token else { return false }
            state.waiting = nil
            return true
        }
    }

    /// Discard the waiting frame, e.g. when capture stops or the output configuration changes.
    func invalidate() {
        state.withLock {
            $0.source = nil
            $0.waiting = nil
        }
    }
}

/// Keep only the latest preview while the main thread is busy. Queued work never owns an image.
final class PreviewDelivery<Update: Sendable>: Sendable {
    private struct State {
        var generation: UInt64 = 0
        var pending: Update?
    }

    private let state = OSAllocatedUnfairLock(initialState: State())
    private let receive: @MainActor @Sendable (Update) -> Void

    init(_ receive: @escaping @MainActor @Sendable (Update) -> Void) {
        self.receive = receive
    }

    func send(_ update: Update) {
        let generation: UInt64? = state.withLock { state in
            defer { state.pending = update }
            return state.pending == nil ? state.generation : nil
        }
        guard let generation else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let latest: Update? = state.withLock { state in
                guard generation == state.generation else { return nil }
                defer { state.pending = nil }
                return state.pending
            }
            if let latest { receive(latest) }
        }
    }

    func invalidate() {
        state.withLock {
            $0.generation &+= 1
            $0.pending = nil
        }
    }
}
