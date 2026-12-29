import CoreMediaIO
import Foundation

/// All access is confined to the capture engine's serial frame queue.
final class VirtualCameraOutput {
    var configuration = OutputConfiguration()
    private var device: CMIODeviceID?
    private var stream: CMIOStreamID?
    private var bufferQueue: CMSimpleQueue?
    private var nextDiscovery: TimeInterval = 0
    private var lastEnqueued: TimeInterval = 0

    func send(_ sample: CMSampleBuffer, permit: PrivacyOutputGate.Permit) throws -> Bool {
        let now = ProcessInfo.processInfo.systemUptime
        if bufferQueue == nil {
            guard now >= nextDiscovery else { return false }
            nextDiscovery = now + 2
            try connect()
        }
        guard let bufferQueue else { return false }
        guard CMSimpleQueueGetCount(bufferQueue) < CMSimpleQueueGetCapacity(bufferQueue) else {
            if now - lastEnqueued > 1 {
                disconnect()
                return false
            }
            return true
        }
        let retained = Unmanaged.passRetained(sample)
        guard let status = permit.commit({ CMSimpleQueueEnqueue(bufferQueue, element: retained.toOpaque()) }) else {
            retained.release()
            return false
        }
        if status != noErr {
            retained.release()
            disconnect()
            try VideoBuffers.check(status)
        }
        lastEnqueued = now
        return true
    }

    private func connect() throws {
        guard let candidate = try CMIOProperties.betterCamDevice() else { return }
        let streams = try CMIOProperties.objects(candidate, selector: CMIOObjectPropertySelector(kCMIODevicePropertyStreams))
        for candidateStream in streams {
            let direction = try CMIOProperties.uint32(candidateStream, selector: CMIOObjectPropertySelector(kCMIOStreamPropertyDirection))
            guard direction == 0 else { continue }
            try CMIOProperties.configure(candidateStream, for: configuration)
            var queue: Unmanaged<CMSimpleQueue>?
            try VideoBuffers.check(CMIOStreamCopyBufferQueue(candidateStream, { _, _, _ in }, nil, &queue))
            guard let ownedQueue = queue?.takeRetainedValue() else { throw VideoError.allocation }
            try VideoBuffers.check(CMIODeviceStartStream(candidate, candidateStream))
            device = candidate
            stream = candidateStream
            bufferQueue = ownedQueue
            return
        }
    }

    func disconnect() {
        if let device, let stream, CMIODeviceStopStream(device, stream) == noErr, let bufferQueue {
            // Once the consumer stops, release samples still waiting in the pointer queue.
            while let pointer = CMSimpleQueueDequeue(bufferQueue) {
                Unmanaged<CMSampleBuffer>.fromOpaque(pointer).release()
            }
        }
        bufferQueue = nil
        stream = nil
        device = nil
        nextDiscovery = 0
        lastEnqueued = 0
    }
}
