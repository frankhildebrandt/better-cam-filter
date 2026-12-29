import AVFoundation
import CoreImage
import Foundation
import os

enum PreviewSource: Sendable { case mainWindow, gestures }

/// Device lifecycle is independent from rendering. Tests use an in-memory session that
/// can refuse one device without requesting camera permission or touching AVFoundation.
protocol CameraSession: Sendable {
    var notificationSource: AnyObject { get }
    func requestAccess() async -> Bool
    func start(deviceID: String, configuration: OutputConfiguration) async throws
    func stop() async
}

/// AVFoundation reports a failed start both through startRunning and a runtime error
/// notification. Classify the notification on its posting queue, before dispatching to
/// the main actor, so a failed attempt cannot later stop a successfully restored session.
final class CameraSessionMonitor: Sendable {
    private enum Phase: Sendable, Equatable { case idle, starting, failed, running(UUID) }
    private let phase = OSAllocatedUnfairLock(initialState: Phase.idle)

    func start(_ session: any CameraSession, deviceID: String, configuration: OutputConfiguration) async throws {
        phase.withLock { $0 = .starting }
        do {
            try await session.start(deviceID: deviceID, configuration: configuration)
            let success = phase.withLock { state in
                guard state == .starting else { return false }
                state = .running(UUID())
                return true
            }
            if !success {
                await session.stop()
                throw CaptureError.startFailed
            }
        } catch {
            invalidate()
            throw error
        }
    }

    func recordError() -> UUID? {
        phase.withLock { state in
            if case .running(let id) = state { return id }
            if state == .starting { state = .failed }
            return nil
        }
    }

    func isCurrent(_ id: UUID) -> Bool { phase.withLock { $0 == .running(id) } }
    func invalidate() { phase.withLock { $0 = .idle } }
}

struct CaptureUpdate: Sendable {
    let preview: CGImage?
    let outputPreview: CGImage?
    let roomPreview: CGImage?
    let roomDetection: RoomDetection
    let learningReport: RoomLearningReport?
    let outputConnected: Bool
    let error: String?
    let inputResolution: String
    let framesPerSecond: Int
    let detectedGesture: GestureKind?
    let gestureError: String?
    let privacy: CameraPrivacy
    let permit: PrivacyOutputGate.Permit
    let quality: CaptureQuality
}

/// Two serial stages overlap: camera frames arrive on `analysisQueue`, which runs Vision or Core ML,
/// while session configuration, mask refinement, composition and CMIO transport share `queue`.
/// Each mask therefore still belongs to exactly its own frame.
final class CaptureEngine: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, CameraSession, @unchecked Sendable {
    private let queue = DispatchQueue(label: "de.bettercam.capture", qos: .userInitiated, autoreleaseFrequency: .workItem)
    private let analysisQueue = DispatchQueue(label: "de.bettercam.analysis", qos: .userInitiated, autoreleaseFrequency: .workItem)
    private let session = AVCaptureSession()
    private let analysis = FrameAnalysisStage()
    private let handoff = FrameHandoff()
    private let processor = FrameProcessor()
    private let privacyGate = PrivacyOutputGate()
    private var changingScene = false
    private var adaptive = false
    private var load = CaptureLoadGovernor()
    private var analysisNeedsReactionMask = false
    private let output = VirtualCameraOutput()
    private var outputEnabled = true
    private let stage: StageFeed
    private let face: FaceFeed
    private var stageError: String?
    private var nextPreview: TimeInterval = 0
    private var visiblePreviews = Set<PreviewSource>()
    private var previewOriginal = false
    private var previewMask = false
    private var roomPreview = false
    private var statisticsStarted: TimeInterval = 0
    private var processedFrames = 0
    private var framesPerSecond = 0
    private var outputError: String?
    private var outputConfiguration = OutputConfiguration()
    private let updates: PreviewDelivery<CaptureUpdate>
    /// Previews only monitor the stream; reading back full 1080p or 4K frames would cost several ms each.
    private static let previewMaxWidth: CGFloat = 1280

    var notificationSource: AnyObject { session }

    init(stage: StageFeed, face: FaceFeed, onUpdate: @escaping @MainActor @Sendable (CaptureUpdate) -> Void) {
        self.stage = stage
        self.face = face
        self.updates = PreviewDelivery(onUpdate)
    }

    func requestAccess() async -> Bool { await AVCaptureDevice.requestAccess(for: .video) }

    func start(deviceID: String, configuration: OutputConfiguration) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async {
                do {
                    self.stopOnQueue()
                    self.outputConfiguration = configuration.sanitized
                    self.processor.outputConfiguration = self.outputConfiguration
                    self.output.configuration = self.outputConfiguration
                    let analysisConfiguration = self.outputConfiguration
                    self.analysisQueue.async { self.analysis.outputConfiguration = analysisConfiguration }
                    let video = try self.configure(deviceID: deviceID)
                    self.handoff.activate(video)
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
        analysisQueue.async { self.analysis.backgroundEnabled = image != nil }
    }

    /// Switch between model settings and a camera-specific Vision profile between two analyzed frames.
    func setSegmentationConfiguration(_ configuration: SegmentationConfiguration, roomMode: RoomMode,
                                      learning: [UUID: RoomLearningSetup]) {
        let effective = roomMode.usesVision ? SegmentationConfiguration(appleSettings: configuration.appleSettings) : configuration
        analysisQueue.async {
            self.analysis.segmentationConfiguration = effective
            self.queue.async {
                self.processor.segmentationConfiguration = effective
                self.processor.roomMode = roomMode
                self.processor.configureLearning(learning)
            }
        }
    }

    /// Settings are enqueued on both queues. Suppress composition until analysis has
    /// drained all preceding work, including frames that still carry the previous mask.
    func beginSceneChange() {
        queue.async {
            self.changingScene = true
            self.privacyGate.invalidate()
            self.updates.invalidate()
        }
    }

    func finishSceneChange() async {
        await withCheckedContinuation { continuation in
            analysisQueue.async {
                self.analysis.reset()
                self.queue.async {
                    self.processor.resetSegmentation()
                    self.processor.resetGestures()
                    self.reportReactionMaskNeed()
                    self.nextPreview = 0
                    self.changingScene = false
                    continuation.resume()
                }
            }
        }
    }

    func setRoomLearning(_ learning: [UUID: RoomLearningSetup]) {
        analysisQueue.async { self.queue.async { self.processor.configureLearning(learning) } }
    }

    func learnRoom(_ target: RoomLearningTarget, report: @escaping @Sendable (RoomLearningUpdate) -> Void) {
        analysisQueue.async { self.analysis.calibration = RoomCalibration(target: target, report: report) }
    }

    func cancelRoomLearning() {
        analysisQueue.async { self.analysis.calibration = nil }
    }

    func setPrivacy(_ policy: PrivacyPolicy) {
        privacyGate.setPolicy(policy)
        updates.invalidate()
        queue.async { self.nextPreview = 0 }
        analysisQueue.async { self.analysis.privacyPolicy = policy }
    }

    func setAdaptive(_ enabled: Bool) {
        queue.async {
            guard self.adaptive != enabled else { return }
            self.adaptive = enabled
            self.resetLoad()
        }
    }

    private func resetLoad() {
        load = CaptureLoadGovernor()
        analysisQueue.async { self.analysis.quality = .full }
    }

    private func measureLoad(started: TimeInterval) {
        guard adaptive else { return }
        let process = ProcessInfo.processInfo
        let end = process.systemUptime
        let previous = load.quality
        load.record(cost: end - started, at: end, output: outputConfiguration,
                    thermal: process.thermalState, lowPower: process.isLowPowerModeEnabled,
                    covered: processor.privacy.coversCamera)
        let quality = load.quality
        if quality != previous { analysisQueue.async { self.analysis.quality = quality } }
    }

    /// Cut the person out for the HyprAvatar stage, whether or not a replacement background is active.
    func setStageEnabled(_ enabled: Bool) {
        queue.async {
            self.processor.stageEnabled = enabled
            if !enabled { self.stageError = nil }
        }
        analysisQueue.async { self.analysis.stageEnabled = enabled }
    }

    /// Leave the virtual camera to the HyprAvatar stage, or take it back. It accepts one producer at a time.
    func setOutputEnabled(_ enabled: Bool) async {
        await withCheckedContinuation { continuation in
            queue.async {
                self.outputEnabled = enabled
                if !enabled { self.output.disconnect() }
                continuation.resume()
            }
        }
    }

    func setKeepMask(_ image: CGImage?) {
        queue.async { self.processor.keepMask = image.map { CIImage(cgImage: $0) } }
    }

    func setPreviewOriginal(_ enabled: Bool) {
        queue.async {
            self.previewOriginal = enabled
            self.processor.learningSuspended = self.roomPreview || self.previewOriginal
        }
    }

    func setRoomPreview(_ enabled: Bool) {
        queue.async {
            self.roomPreview = enabled
            self.processor.learningSuspended = self.roomPreview || self.previewOriginal
        }
    }

    func setPreviewMask(_ enabled: Bool) {
        queue.async { self.previewMask = enabled }
    }

    func setPreviewVisible(_ visible: Bool, for source: PreviewSource) {
        queue.async {
            if source == .gestures && !visible { self.processor.endGesturePreview() }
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
            guard self.session.isRunning, self.visiblePreviews.contains(.gestures) else { return }
            self.processor.previewReaction(reaction, for: gesture, at: CMClockGetTime(CMClockGetHostTimeClock()).seconds)
        }
    }

    func setGestureRehearsal(_ enabled: Bool) {
        queue.async { self.processor.rehearsing = enabled && self.visiblePreviews.contains(.gestures) }
    }

    func shutdown() { queue.sync { stopOnQueue() } }

    private func stopOnQueue() {
        privacyGate.invalidate()
        handoff.invalidate()
        updates.invalidate()
        session.stopRunning()
        analysisQueue.async { self.analysis.reset() }
        resetLoad()
        processor.resetSegmentation()
        processor.resetGestures()
        reportReactionMaskNeed()
        output.disconnect()
        nextPreview = 0
        statisticsStarted = ProcessInfo.processInfo.systemUptime
        processedFrames = 0
        framesPerSecond = 0
        outputError = nil
        stageError = nil
    }

    private func configure(deviceID: String) throws -> AVCaptureVideoDataOutput {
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
        video.setSampleBufferDelegate(self, queue: analysisQueue)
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
        if let range = device.activeFormat.videoSupportedFrameRateRanges.min(by: {
            abs(min($0.maxFrameRate, max($0.minFrameRate, requestedRate)) - requestedRate)
                < abs(min($1.maxFrameRate, max($1.minFrameRate, requestedRate)) - requestedRate)
        }) {
            let rate = min(range.maxFrameRate, max(range.minFrameRate, requestedRate))
            let duration = rate == range.maxFrameRate ? range.minFrameDuration
                : (rate == range.minFrameRate ? range.maxFrameDuration : outputConfiguration.frameDuration)
            device.activeVideoMinFrameDuration = duration
            device.activeVideoMaxFrameDuration = duration
        }
        return video
    }

    /// Runs on `analysisQueue`. A frame is dropped when another analyzed frame still waits for composition.
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let now = ProcessInfo.processInfo.systemUptime
        guard handoff.accepts(output), let input = sampleBuffer.imageBuffer, analysis.admit(at: now) else { return }
        guard let token = handoff.reserve(for: output) else { return }
        let frame = analysis.analyze(input, at: CMClockGetTime(CMClockGetHostTimeClock()))
        queue.async {
            guard self.handoff.begin(token), self.session.isRunning, !self.changingScene else { return }
            self.compose(frame)
            self.measureLoad(started: now)
        }
    }

    /// Tell the analysis stage when rear reactions start or stop needing a person mask.
    private func reportReactionMaskNeed() {
        let needed = processor.reactionsNeedMask
        guard needed != analysisNeedsReactionMask else { return }
        analysisNeedsReactionMask = needed
        analysisQueue.async { self.analysis.reactionsNeedMask = needed }
    }

    /// Runs on `queue`: refine, compose, send to the virtual camera and publish previews.
    private func compose(_ frame: AnalyzedFrame) {
        let input = frame.input
        let now = ProcessInfo.processInfo.systemUptime
        let permit = privacyGate.beginFrame(frame.privacy, revision: frame.privacyRevision)
        // Face motion needs a visible camera, but does not depend on a successful background mask.
        face.read(input, at: now, permit: permit)
        let wasCovered = processor.privacy.coversCamera
        processor.privacyPolicy = permit.policy
        defer { reportReactionMaskNeed() }
        do {
            guard let processed = try processor.process(frame) else { return }
            // A change during a long GPU render supersedes even a previously positive observation.
            guard permit.isCurrent else { return }
            if processor.privacy.coversCamera != wasCovered { nextPreview = 0 }
            sendToStage(frame, permit: permit)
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
                connected = try self.outputEnabled && self.output.send(processed, permit: permit)
                if connected { outputError = nil }
            } catch {
                connected = false
                outputError = error.localizedDescription
            }
            guard now >= nextPreview, let buffer = processed.imageBuffer else { return }
            nextPreview = now + (visiblePreviews.isEmpty ? 1 : 1.0 / 15.0)
            let alternate = (previewOriginal || roomPreview) ? frame.foreground : (previewMask ? processor.backgroundMask : nil)
            let previews = Self.renderPreviews(for: visiblePreviews, alternate: alternate,
                                               output: CIImage(cvPixelBuffer: buffer), localTest: processor.gesturePreview,
                                               privacy: processor.privacy) {
                let preview = FrameComposition.preview($0.cropped(to: outputConfiguration.bounds), maxWidth: Self.previewMaxWidth)
                return processor.context.createCGImage(preview, from: preview.extent)
            }
            let showRoom = roomPreview && !processor.privacy.coversCamera
            updates.send(CaptureUpdate(preview: showRoom ? nil : previews.main, outputPreview: previews.gestures,
                                       roomPreview: showRoom ? previews.main : nil, roomDetection: processor.roomDetection,
                                       learningReport: processor.learningReport,
                                       outputConnected: connected, error: outputError ?? stageError,
                                       inputResolution: "\(CVPixelBufferGetWidth(input)) × \(CVPixelBufferGetHeight(input))",
                                       framesPerSecond: framesPerSecond, detectedGesture: processor.detectedGesture,
                                       gestureError: processor.gestureError, privacy: processor.privacy,
                                       permit: permit, quality: frame.quality))
        } catch {
            guard now >= nextPreview else { return }
            nextPreview = now + 1
            updates.send(CaptureUpdate(preview: nil, outputPreview: nil, roomPreview: nil,
                                       roomDetection: processor.roomDetection, learningReport: nil,
                                       outputConnected: false, error: error.localizedDescription,
                                       inputResolution: "\(CVPixelBufferGetWidth(input)) × \(CVPixelBufferGetHeight(input))",
                                       framesPerSecond: 0, detectedGesture: nil, gestureError: processor.gestureError,
                                       privacy: processor.privacy, permit: permit, quality: frame.quality))
        }
    }

    /// A frame without a mask is skipped, because it would show the real room. The stage never interrupts the camera.
    private func sendToStage(_ frame: AnalyzedFrame, permit: PrivacyOutputGate.Permit) {
        guard processor.stageEnabled, let mask = processor.personMask else { return }
        do {
            let image = processor.privacy.coversCamera ? CIImage(color: .black).cropped(to: frame.foreground.extent) : frame.foreground
            try stage.send(image, mask: mask, at: frame.time, using: processor.context, permit: permit)
            stageError = nil
        } catch {
            stageError = "HyprAvatar-Bühne: \(error.localizedDescription)"
        }
    }

    static func renderPreviews(for visible: Set<PreviewSource>, alternate: CIImage?, output: CIImage,
                               localTest: CIImage? = nil, privacy: CameraPrivacy = .off,
                               render: (CIImage) -> CGImage?) -> (main: CGImage?, gestures: CGImage?) {
        let main = visible.contains(.mainWindow), gestures = visible.contains(.gestures)
        // A mask editor or local reaction may still hold a camera frame from just before the transition.
        let alternate = privacy.coversCamera ? nil : alternate
        let localTest = privacy.coversCamera ? nil : localTest
        let colorImage = (gestures && localTest == nil) || (main && alternate == nil) ? render(output) : nil
        let mainPreview = main ? (alternate.map(render) ?? colorImage) : nil
        let gesturePreview = gestures ? (localTest.map(render) ?? colorImage) : nil
        return (mainPreview, gesturePreview)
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
