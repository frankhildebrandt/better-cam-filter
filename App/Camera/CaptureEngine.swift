import AVFoundation
import CoreImage
import Foundation

enum PreviewSource: Sendable { case mainWindow, gestures }

struct CaptureUpdate: Sendable {
    let preview: CGImage?
    let outputPreview: CGImage?
    let outputConnected: Bool
    let error: String?
    let inputResolution: String
    let framesPerSecond: Int
    let detectedGesture: GestureKind?
    let gestureError: String?
}

/// Session configuration, processing, and CMIO transport share one serial executor.
final class CaptureEngine: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let queue = DispatchQueue(label: "de.bettercam.capture", qos: .userInitiated)
    private let session = AVCaptureSession()
    private let processor = FrameProcessor()
    private let output = VirtualCameraOutput()
    private var nextPreview: TimeInterval = 0
    private var visiblePreviews = Set<PreviewSource>()
    private var limitCaptureRate = false
    private var nextFrame: TimeInterval = 0
    private var previewOriginal = false
    private var previewMask = false
    private var statisticsStarted: TimeInterval = 0
    private var processedFrames = 0
    private var framesPerSecond = 0
    private var outputError: String?
    private var outputConfiguration = OutputConfiguration()
    private let updateLock = NSLock()
    private var pendingUpdate: CaptureUpdate?
    private let onUpdate: @MainActor @Sendable (CaptureUpdate) -> Void

    var captureSession: AVCaptureSession { session }

    init(onUpdate: @escaping @MainActor @Sendable (CaptureUpdate) -> Void) {
        self.onUpdate = onUpdate
    }

    func start(deviceID: String, configuration: OutputConfiguration) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async {
                do {
                    self.stopOnQueue()
                    self.outputConfiguration = configuration.sanitized
                    self.processor.outputConfiguration = self.outputConfiguration
                    self.output.configuration = self.outputConfiguration
                    try self.configure(deviceID: deviceID)
                    self.session.startRunning()
                    guard self.session.isRunning else { throw CaptureError.startFailed }
                    continuation.resume()
                } catch {
                    self.stopOnQueue()
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    func stop() async {
        await withCheckedContinuation { continuation in
            queue.async {
                self.stopOnQueue()
                continuation.resume()
            }
        }
    }

    func setBackground(_ image: CGImage?) {
        queue.async { self.processor.background = image.map { CIImage(cgImage: $0) } }
    }

    func setSegmentationConfiguration(_ configuration: SegmentationConfiguration) {
        queue.async { self.processor.segmentationConfiguration = configuration }
    }

    func setKeepMask(_ image: CGImage?) {
        queue.async { self.processor.keepMask = image.map { CIImage(cgImage: $0) } }
    }

    func setPreviewOriginal(_ enabled: Bool) {
        queue.async { self.previewOriginal = enabled }
    }

    func setPreviewMask(_ enabled: Bool) {
        queue.async { self.previewMask = enabled }
    }

    func setPreviewVisible(_ visible: Bool, for source: PreviewSource) {
        queue.async {
            guard self.visiblePreviews.contains(source) != visible else { return }
            if visible { self.visiblePreviews.insert(source) } else { self.visiblePreviews.remove(source) }
            self.nextPreview = 0
        }
    }

    func setGestureConfiguration(_ configuration: GestureConfiguration) {
        queue.async { self.processor.gestureConfiguration = configuration }
    }

    func previewReaction(_ reaction: ReactionKind, for gesture: GestureKind) {
        queue.async {
            guard self.session.isRunning else { return }
            self.processor.previewReaction(reaction, for: gesture, at: CMClockGetTime(CMClockGetHostTimeClock()).seconds)
        }
    }

    func shutdown() { queue.sync { stopOnQueue() } }

    private func stopOnQueue() {
        session.stopRunning()
        updateLock.withLock { pendingUpdate = nil }
        processor.resetSegmentation()
        processor.resetGestures()
        output.disconnect()
        nextFrame = 0
        nextPreview = 0
        statisticsStarted = ProcessInfo.processInfo.systemUptime
        processedFrames = 0
        framesPerSecond = 0
        outputError = nil
    }

    private func configure(deviceID: String) throws {
        guard deviceID.caseInsensitiveCompare(CameraConfiguration.deviceID.uuidString) != .orderedSame,
              let device = AVCaptureDevice(uniqueID: deviceID) else { throw CaptureError.missingCamera }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.inputs.forEach(session.removeInput)
        session.outputs.forEach(session.removeOutput)
        let input = try AVCaptureDeviceInput(device: device)
        guard session.canAddInput(input) else { throw CaptureError.missingCamera }
        session.addInput(input)
        let video = AVCaptureVideoDataOutput()
        video.alwaysDiscardsLateVideoFrames = true
        video.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        video.setSampleBufferDelegate(self, queue: queue)
        guard session.canAddOutput(video) else { throw CaptureError.startFailed }
        session.addOutput(video)
        try device.lockForConfiguration()
        defer { device.unlockForConfiguration() }
        // Prefer the requested size and cadence; lower-resolution cameras may still be upscaled.
        let requestedRate = Double(outputConfiguration.frameRate)
        let candidates = device.formats.filter {
            $0.videoSupportedFrameRateRanges.contains { $0.minFrameRate <= requestedRate && $0.maxFrameRate >= requestedRate }
        }
        let formats = candidates.isEmpty ? device.formats : candidates
        let targetWidth = outputConfiguration.width
        if let format = formats.min(by: { left, right in
            func cost(_ format: AVCaptureDevice.Format) -> Int {
                let dimensions = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
                let undersized = dimensions.width < targetWidth ? targetWidth : 0
                return abs(Int(dimensions.width) - targetWidth) + abs(Int(dimensions.height) - outputConfiguration.height) + undersized
            }
            return cost(left) < cost(right)
        }) {
            device.activeFormat = format
        }
        limitCaptureRate = true
        if let range = device.activeFormat.videoSupportedFrameRateRanges.min(by: {
            abs(min($0.maxFrameRate, max($0.minFrameRate, requestedRate)) - requestedRate)
                < abs(min($1.maxFrameRate, max($1.minFrameRate, requestedRate)) - requestedRate)
        }) {
            let rate = min(range.maxFrameRate, max(range.minFrameRate, requestedRate))
            let duration = rate == range.maxFrameRate ? range.minFrameDuration
                : (rate == range.minFrameRate ? range.maxFrameDuration : outputConfiguration.frameDuration)
            device.activeVideoMinFrameDuration = duration
            device.activeVideoMaxFrameDuration = duration
            // At the negotiated rate every delivered sample is wanted, even after callback jitter.
            limitCaptureRate = rate > requestedRate + 0.001
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard session.isRunning, let input = sampleBuffer.imageBuffer else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if limitCaptureRate {
            guard now + 0.001 >= nextFrame else { return }
            let interval = 1.0 / Double(outputConfiguration.frameRate)
            nextFrame = nextFrame == 0 ? now + interval : max(nextFrame + interval, now)
        }
        do {
            let needsMask = visiblePreviews.contains(.mainWindow) && previewMask && !previewOriginal && now >= nextPreview
            let processed = try processor.process(input, at: CMClockGetTime(CMClockGetHostTimeClock()), keepPreviewMask: needsMask)
            processedFrames += 1
            let elapsed = ProcessInfo.processInfo.systemUptime - statisticsStarted
            if elapsed >= 1 {
                framesPerSecond = Int((Double(processedFrames) / elapsed).rounded())
                statisticsStarted = ProcessInfo.processInfo.systemUptime
                processedFrames = 0
            }
            // Transport failures must not interrupt the independent local preview.
            let connected: Bool
            do {
                connected = try self.output.send(processed)
                if connected { outputError = nil }
            } catch {
                connected = false
                outputError = error.localizedDescription
            }
            guard now >= nextPreview, let buffer = processed.imageBuffer else { return }
            nextPreview = now + (visiblePreviews.isEmpty ? 1 : 1.0 / 15.0)
            let alternate = previewOriginal && visiblePreviews.contains(.mainWindow)
                ? FrameComposition.aspectFill(CIImage(cvPixelBuffer: input), in: outputConfiguration.bounds)
                : processor.previewMask
            let previews = Self.renderPreviews(for: visiblePreviews, alternate: alternate, output: CIImage(cvPixelBuffer: buffer)) {
                processor.context.createCGImage($0, from: outputConfiguration.bounds)
            }
            publish(CaptureUpdate(preview: previews.main, outputPreview: previews.gestures, outputConnected: connected, error: outputError,
                                   inputResolution: "\(CVPixelBufferGetWidth(input)) × \(CVPixelBufferGetHeight(input))",
                                   framesPerSecond: framesPerSecond, detectedGesture: processor.detectedGesture,
                                   gestureError: processor.gestureError))
        } catch {
            guard now >= nextPreview else { return }
            nextPreview = now + 1
            publish(CaptureUpdate(preview: nil, outputPreview: nil, outputConnected: false, error: error.localizedDescription,
                                   inputResolution: "\(CVPixelBufferGetWidth(input)) × \(CVPixelBufferGetHeight(input))",
                                   framesPerSecond: 0, detectedGesture: nil, gestureError: processor.gestureError))
        }
    }

    /// A busy main thread resumes with the current preview, without replaying older images.
    private func publish(_ update: CaptureUpdate) {
        let schedule = updateLock.withLock {
            let wasEmpty = pendingUpdate == nil
            pendingUpdate = update
            return wasEmpty
        }
        guard schedule else { return }
        DispatchQueue.main.async {
            let latest = self.updateLock.withLock {
                defer { self.pendingUpdate = nil }
                return self.pendingUpdate
            }
            if let latest { self.onUpdate(latest) }
        }
    }

    static func renderPreviews(for visible: Set<PreviewSource>, alternate: CIImage?, output: CIImage,
                               render: (CIImage) -> CGImage?) -> (main: CGImage?, gestures: CGImage?) {
        let main = visible.contains(.mainWindow), gestures = visible.contains(.gestures)
        let colorImage = gestures || (main && alternate == nil) ? render(output) : nil
        if main, let alternate { return (render(alternate), colorImage) }
        return (main ? colorImage : nil, gestures ? colorImage : nil)
    }
}

enum CaptureError: LocalizedError {
    case missingCamera, startFailed
    var errorDescription: String? {
        switch self {
        case .missingCamera: "Die ausgewählte Kamera ist nicht verfügbar."
        case .startFailed: "Die Kamera konnte nicht gestartet werden."
        }
    }
}
