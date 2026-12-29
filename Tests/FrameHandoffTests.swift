import Foundation
import Testing
@testable import BetterCamCore

struct FrameHandoffTests {
    @Test func onlyOneFrameMayWaitForComposition() {
        let handoff = FrameHandoff()
        let output = NSObject()
        handoff.activate(output)
        let first = handoff.reserve(for: output)
        #expect(first != nil)
        #expect(handoff.reserve(for: output) == nil)
        #expect(handoff.begin(first!))
        #expect(handoff.reserve(for: output) != nil)
    }

    @Test func invalidatedFramesAreRejectedAndFreeTheSlot() {
        let handoff = FrameHandoff()
        let old = NSObject(), output = NSObject()
        handoff.activate(old)
        let stale = handoff.reserve(for: old)!
        handoff.invalidate()
        #expect(!handoff.accepts(old))
        #expect(handoff.reserve(for: old) == nil)
        handoff.activate(output)
        // A callback from the previous output can arrive after the new session starts.
        #expect(!handoff.accepts(old))
        #expect(handoff.reserve(for: old) == nil)
        #expect(handoff.accepts(output))
        let current = handoff.reserve(for: output)
        #expect(current != nil)
        #expect(!handoff.begin(stale))
        #expect(handoff.reserve(for: output) == nil) // The stale frame must not release the current reservation.
        #expect(handoff.begin(current!))
    }

    @Test func aFrameCanBeginOnlyOnce() {
        let handoff = FrameHandoff()
        let output = NSObject()
        handoff.activate(output)
        let token = handoff.reserve(for: output)!
        #expect(handoff.begin(token))
        #expect(!handoff.begin(token))
    }

    @Test @MainActor func slowPreviewConsumerReceivesOnlyLatestUpdate() async {
        var delivered = [Int]()
        let delivery = PreviewDelivery<Int> { delivered.append($0) }
        defer { delivery.invalidate() }
        for frame in 1...1_000 { delivery.send(frame) }
        #expect(delivered.isEmpty)
        await flushMainQueue()
        #expect(delivered == [1_000])
        delivery.send(1_001)
        await flushMainQueue()
        #expect(delivered == [1_000, 1_001])
    }

    @Test @MainActor func queuedPreviewsAreDiscardedOnStopAndRestart() async {
        var delivered = [Int]()
        let delivery = PreviewDelivery<Int> { delivered.append($0) }
        defer { delivery.invalidate() }
        delivery.send(1)
        delivery.invalidate()
        await flushMainQueue()
        #expect(delivered.isEmpty)
        delivery.send(2)
        delivery.invalidate()
        delivery.send(3)
        await flushMainQueue()
        #expect(delivered == [3])
    }

    @MainActor private func flushMainQueue() async {
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
    }
}
