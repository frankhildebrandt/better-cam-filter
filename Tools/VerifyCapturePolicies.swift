import CoreImage
import CoreMedia
import Foundation

/// Exercise both sides of the analysis handoff with synthetic images and gesture observations.
enum VerifyCapturePolicies {
    @MainActor
    static func run() async throws {
        verifySettings()
        verifyRehearsal()
        let processor = FrameProcessor()
        processor.outputConfiguration = OutputConfiguration(resolution: .hd720, frameRate: 60)
        try verifyAdmission(processor)
        try verifyLocalReaction(processor)
        try verifyPrivacy(processor)
        print("Local gesture tests, absence protection and adaptive capture policies passed.")
    }

    @MainActor
    private static func verifySettings() {
        let suite = "de.bettercam.capture-tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let camera = CameraModel(defaults: defaults)
        precondition(!camera.automaticPrivacy && !camera.adaptivePowerSaving && camera.absenceDelay == .normal)
        camera.isEditingKeepMask = true
        camera.automaticPrivacy = true
        precondition(camera.privacy == .checking && !camera.isEditingKeepMask)
        camera.absenceDelay = .immediate
        camera.adaptivePowerSaving = true
        camera.rehearsingGestures = true
        let restored = CameraModel(defaults: defaults)
        precondition(restored.automaticPrivacy && restored.adaptivePowerSaving && restored.absenceDelay == .immediate)
        precondition(!restored.rehearsingGestures && !restored.gestureConfiguration.enabled)
        camera.endPreview(.gestures)
        camera.automaticPrivacy = false
        precondition(!camera.rehearsingGestures && camera.privacy == .off)
    }

    private static func verifyAdmission(_ processor: FrameProcessor) throws {
        let analysis = FrameAnalysisStage()
        let output = processor.outputConfiguration
        let input = try render(CIImage(color: .black).cropped(to: output.bounds), using: processor)
        analysis.outputConfiguration = output
        for (quality, rate) in [(CaptureQuality.full, 60.0), (.reduced, 24), (.economical, 15), (.full, 60)] {
            analysis.quality = quality
            precondition(analysis.admit(at: 1))
            precondition(!analysis.admit(at: 1 + 0.5 / rate))
            precondition(analysis.admit(at: 1 + 1 / rate))
            precondition(analysis.outputConfiguration == output)
            let frame = analysis.analyze(input, at: CMTime(value: 1, timescale: 1))
            precondition(frame.quality == quality && frame.privacy == .off && frame.segmentation == nil)
        }
        analysis.privacyPolicy = PrivacyPolicy(delay: .immediate, revision: 3)
        analysis.backgroundEnabled = true
        let empty = analysis.analyze(input, at: CMTime(value: 2, timescale: 1))
        precondition(empty.privacy.coversCamera && empty.privacyRevision == 3 && empty.segmentation == nil)
    }

    private static func verifyRehearsal() {
        let image = CIImage(color: .black).cropped(to: CGRect(x: 0, y: 0, width: 320, height: 180))
        let pose = GestureObservation(gesture: .peace, anchor: CGPoint(x: 0.5, y: 0.5))
        let reactions = GestureReactionProcessor()
        func observe(_ pose: GestureObservation?, at time: Double, error: String? = nil)
            -> (live: ReactionLayers, local: ReactionLayers?) {
            let sample = GestureAnalysisResult(observation: pose, time: time, error: error)
            return reactions.frame(for: image, at: time, observation: sample)
        }
        func hold(start: Double) -> (live: ReactionLayers, local: ReactionLayers?) {
            for tick in 0..<10 { _ = observe(pose, at: start + Double(tick) / 10) }
            return observe(pose, at: start + 1)
        }
        for enabled in [false, true] {
            reactions.configuration.enabled = enabled
            reactions.rehearsing = true
            let test = hold(start: 1)
            precondition(test.local?.foreground != nil && test.live.foreground == nil && test.live.background == nil)
            _ = observe(nil, at: 2.01, error: "Test")
            _ = reactions.frame(for: image, at: 2.02, observation: nil)
            reactions.endPreview()
            reactions.rehearsing = true
            reactions.endPreview()
            let ended = reactions.frame(for: image, at: 2.1, observation: nil)
            precondition(ended.local == nil && ended.live.foreground == nil && reactions.configuration.enabled == enabled)
            // Neither a pending detection nor a detector error means the hand was released.
            _ = observe(nil, at: 2.2, error: "Test")
            let held = hold(start: 2.3)
            precondition(held.local == nil && held.live.foreground == nil)
            _ = observe(nil, at: 3.4)
            let missedDetection = hold(start: 3.5)
            precondition(missedDetection.live.foreground == nil)
            for step in 0...4 { _ = observe(nil, at: 4.6 + Double(step) / 10) }
            let normal = hold(start: 5.1)
            precondition(normal.local == nil && (normal.live.foreground != nil) == enabled)
            // End while the first detector request is still in flight.
            reactions.rehearsing = true
            reactions.endPreview()
            let pending = hold(start: 7)
            precondition(pending.live.foreground == nil && pending.local == nil)
        }
    }

    private static func verifyLocalReaction(_ processor: FrameProcessor) throws {
        let before = try makeFrame(processor, color: .black, at: 0)
        let baseline = try pixels(processor.process(before)!.imageBuffer!)
        processor.previewReaction(.pawFive, for: .openPalm, at: 1)
        let frame = try makeFrame(processor, color: .black, at: 2)
        let output = try processor.process(frame)!.imageBuffer!
        let live = try pixels(output)
        precondition(live == baseline)
        let local = processor.gesturePreview!
        let localPixels = try pixels(render(local, using: processor))
        precondition(localPixels != baseline)

        let color = CIImage(cvPixelBuffer: output)
        let normal = processor.context.createCGImage(color, from: color.extent)!
        let test = processor.context.createCGImage(local, from: local.extent)!
        for visible: Set<PreviewSource> in [[], [.mainWindow], [.gestures], [.mainWindow, .gestures]] {
            var count = 0
            let previews = CaptureEngine.renderPreviews(for: visible, alternate: nil, output: color, localTest: local) {
                count += 1
                precondition($0 === color || $0 === local)
                return $0 === color ? normal : test
            }
            precondition(count == visible.count)
            precondition(previews.main === (visible.contains(.mainWindow) ? normal : nil))
            precondition(previews.gestures === (visible.contains(.gestures) ? test : nil))
        }
        processor.endGesturePreview()
        _ = try processor.process(frame)
        precondition(processor.gesturePreview == nil)
    }

    private static func verifyPrivacy(_ processor: FrameProcessor) throws {
        let output = processor.outputConfiguration
        processor.stageEnabled = true
        processor.privacyPolicy = PrivacyPolicy(delay: .normal, revision: 0)
        processor.background = CIImage(color: .blue).cropped(to: output.bounds)
        processor.keepMask = CIImage(color: .white).cropped(to: output.bounds)
        var covered: Data?
        // A frame already in flight when privacy starts may still be tagged as .off.
        for (index, state) in [CameraPrivacy.off, .checking, .away, .unavailable].enumerated() {
            let frame = try makeFrame(processor, color: index.isMultiple(of: 2) ? .red : .green,
                                      at: Int64(index + 3), privacy: state)
            processor.previewReaction(.pawFive, for: .openPalm, at: frame.time.seconds - 1)
            let sample = try processor.process(frame)!
            precondition(sample.presentationTimeStamp == frame.time && sample.duration == output.frameDuration)
            precondition(processor.privacy == (state == .off ? .checking : state))
            precondition(processor.gesturePreview == nil && processor.backgroundMask == nil)
            let bytes = try pixels(sample.imageBuffer!)
            if let covered { precondition(bytes == covered) }
            else {
                precondition(stride(from: 3, to: bytes.count, by: 4).allSatisfy { bytes[$0] == 255 })
                covered = bytes
            }
            var mask = [UInt8](repeating: 255, count: output.width * output.height)
            processor.context.render(processor.personMask!, toBitmap: &mask, rowBytes: output.width,
                                     bounds: output.bounds, format: .L8, colorSpace: nil)
            precondition(mask.allSatisfy { $0 == 0 })

            let color = CIImage(cvPixelBuffer: sample.imageBuffer!)
            let previews = CaptureEngine.renderPreviews(for: [.mainWindow, .gestures], alternate: frame.foreground,
                                                        output: color, localTest: frame.foreground, privacy: processor.privacy) {
                precondition($0 === color)
                return processor.context.createCGImage($0, from: output.bounds)
            }
            precondition(previews.main != nil && previews.main === previews.gestures)
        }
        var resumed = try makeFrame(processor, color: .red, at: 7, privacy: .present)
        processor.privacyPolicy = PrivacyPolicy(delay: .immediate, revision: 1)
        let stale = try pixels(processor.process(resumed)!.imageBuffer!)
        precondition(stale == covered && processor.privacy == .checking)
        resumed.privacyRevision = 1
        let missingMask = try processor.process(resumed)
        precondition(missingMask == nil)
        processor.background = nil
        let live = try pixels(processor.process(resumed)!.imageBuffer!)
        precondition(live != covered && processor.gesturePreview == nil && processor.personMask == nil)
    }

    private static func makeFrame(_ processor: FrameProcessor, color: CIColor, at time: Int64,
                                  privacy: CameraPrivacy = .off) throws -> AnalyzedFrame {
        let image = CIImage(color: color).cropped(to: processor.outputConfiguration.bounds)
        let input = try render(image, using: processor)
        return AnalyzedFrame(input: input, time: CMTime(value: time, timescale: 1),
                             foreground: CIImage(cvPixelBuffer: input), segmentation: nil,
                             privacy: privacy, quality: .economical)
    }

    private static func render(_ image: CIImage, using processor: FrameProcessor) throws -> CVPixelBuffer {
        let output = processor.outputConfiguration
        let buffer = try VideoBuffers.makePixelBuffer(from: VideoBuffers.makePool(configuration: output))
        processor.context.render(image, to: buffer, bounds: output.bounds, colorSpace: CGColorSpaceCreateDeviceRGB())
        return buffer
    }

    /// Compare the visible BGRA pixels only. Padding in an IOSurface may be uninitialized.
    private static func pixels(_ buffer: CVPixelBuffer) throws -> Data {
        precondition(CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_32BGRA)
        try VideoBuffers.check(CVPixelBufferLockBaseAddress(buffer, .readOnly))
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        let base = CVPixelBufferGetBaseAddress(buffer)!.assumingMemoryBound(to: UInt8.self)
        let stride = CVPixelBufferGetBytesPerRow(buffer)
        let width = CVPixelBufferGetWidth(buffer) * 4, height = CVPixelBufferGetHeight(buffer)
        var result = Data(capacity: width * height)
        for y in 0..<height { result.append(base + y * stride, count: width) }
        return result
    }
}
