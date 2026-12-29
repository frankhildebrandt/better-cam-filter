import CoreImage
import CoreMedia
import Foundation
import os

/// Feeds the virtual camera with the HyprAvatar stage. It never shows the webcam: without the stage a pause screen appears.
/// Mutable state is confined to `queue`.
final class StageCamera: @unchecked Sendable {
    private let queue = DispatchQueue(label: "de.bettercam.stage-camera", qos: .userInteractive, autoreleaseFrequency: .workItem)
    private let onChange: @MainActor @Sendable (Bool) -> Void
    private let accepts: @Sendable (Int32) -> Bool
    private let context = CIContext(options: [.cacheIntermediates: false])
    private let output = VirtualCameraOutput()
    private let logger = Logger(subsystem: "de.bettercam.app", category: "Stage")
    private var receiver: StageReceiver?
    private var configuration = OutputConfiguration()
    private var pool: CVPixelBufferPool?
    private var pause: CVPixelBuffer?
    private var pauseTimer: DispatchSourceTimer?
    private var lastPicture: TimeInterval = 0
    /// The extension goes black after half a second without a picture.
    private static let patience = 0.4

    /// `onChange` tells whether a stage is connected.
    init(accepts: @escaping @Sendable (Int32) -> Bool, onChange: @escaping @MainActor @Sendable (Bool) -> Void) {
        self.accepts = accepts
        self.onChange = onChange
    }

    func start(at socket: URL, configuration: OutputConfiguration) throws {
        try queue.sync {
            guard receiver == nil else { return }
            self.configuration = configuration
            output.configuration = configuration
            pool = try VideoBuffers.makePool(configuration: configuration)
            pause = try render(AwayPicture.make())
            let receiver = StageReceiver(
                queue: DispatchQueue(label: "de.bettercam.stage-receiver", qos: .userInteractive, target: queue),
                frameRate: configuration.frameRate, accepts: accepts,
                onPicture: { [weak self] in self?.show($0) },
                onChange: { [onChange] connected in DispatchQueue.main.async { onChange(connected) } }
            )
            self.receiver = receiver
            startPause()
        }
        // The server synchronizes with its own queue, which runs on top of ours.
        do { try queue.sync { receiver }?.start(at: socket) } catch {
            stop()
            throw error
        }
    }

    func stop() {
        let last = queue.sync {
            defer { receiver = nil }
            return receiver
        }
        last?.stop()
        queue.sync {
            pauseTimer?.cancel()
            pauseTimer = nil
            pause = nil
            pool = nil
            output.disconnect()
        }
    }

    private func show(_ picture: CVPixelBuffer) {
        guard receiver != nil else { return }
        lastPicture = ProcessInfo.processInfo.systemUptime
        do {
            let fits = CVPixelBufferGetWidth(picture) == configuration.width && CVPixelBufferGetHeight(picture) == configuration.height
            try send(fits ? picture : render(CIImage(cvPixelBuffer: picture)))
        } catch { logger.error("Stage picture not sent: \(error.localizedDescription, privacy: .public)") }
    }

    /// Bridge the time until the stage is there, and the time after it has gone.
    private func startPause() {
        lastPicture = 0
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: 0.2)
        timer.setEventHandler { [weak self] in
            guard let self, let pause, ProcessInfo.processInfo.systemUptime - lastPicture > Self.patience else { return }
            do { try send(pause) } catch { logger.error("Pause screen not sent: \(error.localizedDescription, privacy: .public)") }
        }
        timer.activate()
        pauseTimer = timer
    }

    private func send(_ buffer: CVPixelBuffer) throws {
        let now = CMClockGetTime(CMClockGetHostTimeClock())
        _ = try output.send(VideoBuffers.makeSampleBuffer(buffer, at: now, duration: configuration.frameDuration),
                            permit: .unrestricted)
    }

    private func render(_ image: CIImage) throws -> CVPixelBuffer {
        guard let pool else { throw VideoError.allocation }
        let buffer = try VideoBuffers.makePixelBuffer(from: pool)
        context.render(FrameComposition.aspectFill(image, in: configuration.bounds), to: buffer)
        return buffer
    }
}

enum StageCameraError: LocalizedError {
    case unsigned
    var errorDescription: String? { "Dafür müssen beide Apps vom selben Developer-Team signiert sein." }
}
