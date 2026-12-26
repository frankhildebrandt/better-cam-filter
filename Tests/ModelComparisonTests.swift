import AVFoundation
import CoreImage
import Foundation
import Testing
@testable import BetterCamCore

struct ModelComparisonTests {
    @MainActor private final class ProgressLog {
        var updates: [Double] = []
        nonisolated init() {}
    }

    private let split = [UInt8](repeating: 255, count: 8) + [UInt8](repeating: 0, count: 8)
    private func rgba(_ mask: [UInt8]) -> [UInt8] { mask.flatMap { [$0, $0, $0, 255] } }

    @Test func boundariesConfidenceAndTimingUseTheRenderedMasks() throws {
        var aligned = ModelComparisonMetrics.Accumulator()
        var wrong = ModelComparisonMetrics.Accumulator()
        var flat = ModelComparisonMetrics.Accumulator()
        for (frame, duration) in [10.0, 30, 20, 40].enumerated() {
            let time = Double(frame) / 15
            try aligned.record(colors: rgba(split), mask: split, width: 4, at: time, milliseconds: duration)
            try wrong.record(colors: rgba(split), mask: Array(split.suffix(4)) + split.dropLast(4), width: 4,
                             at: time, milliseconds: duration)
            try flat.record(colors: rgba(split), mask: [UInt8](repeating: 255, count: 16), width: 4,
                            at: time, milliseconds: 1)
        }
        let metrics = try aligned.finish()
        #expect(metrics.quality == 100)
        #expect(metrics.flicker == 0)
        #expect(metrics.framesPerSecond == 40)
        #expect(metrics.latencyMilliseconds == 25)
        #expect(metrics.score(targetFrameRate: 30) == 100)
        #expect(try #require(metrics.score(targetFrameRate: 60)) < 100)
        #expect(try wrong.finish().quality == 50)
        #expect(try flat.finish().score(targetFrameRate: 30) == nil)
    }

    @Test func flickerExcludesSourceMovementAndJumpsBetweenBursts() throws {
        var moving = split
        moving.swapAt(0, 15)
        var stable = ModelComparisonMetrics.Accumulator()
        var flickering = ModelComparisonMetrics.Accumulator()
        for (index, time) in [0.0, 0.06, 0.12, 4.0, 4.06].enumerated() {
            let mask = index == 1 ? moving : split
            try stable.record(colors: rgba(mask), mask: mask, width: 4, at: time, milliseconds: 10)
            try flickering.record(colors: rgba(split), mask: mask, width: 4, at: time, milliseconds: 10)
        }
        #expect(try stable.finish().flicker == 0)
        let measured = try #require(try flickering.finish().flicker)
        #expect(abs(measured - 100.0 * 4 / 48) < 0.0001)
        #expect(try flickering.finish().score(targetFrameRate: 30) == 67.5)
    }

    @Test func aBlankBurstCannotSupplyTheOnlyStationaryEvidence() throws {
        var values = ModelComparisonMetrics.Accumulator()
        let blank = [UInt8](repeating: 0, count: split.count)
        let inverted = Array(split.reversed())
        for burst in 0..<3 {
            for frame in 0..<8 {
                let moving = frame.isMultiple(of: 2) ? split : inverted
                let sample = burst == 1 ? blank : moving
                try values.record(colors: rgba(sample), mask: sample, width: 4,
                                  at: Double(burst * 4) + Double(frame) / 15, milliseconds: 10)
            }
        }
        let metrics = try values.finish()
        #expect(metrics.usableFrames == 16)
        #expect(metrics.flicker == nil)
        #expect(metrics.score(targetFrameRate: 30) == nil)
    }

    @Test func blankMasksBreakTransitionsAndEarnNoPoints() throws {
        var values = ModelComparisonMetrics.Accumulator()
        let black = [UInt8](repeating: 0, count: split.count)
        let white = [UInt8](repeating: 255, count: split.count)
        let inverted = Array(split.reversed())
        // The opposite masks on either side of a gap must not be compared to one another.
        for (frame, mask) in [split, split, black, inverted, inverted, white, split, split].enumerated() {
            try values.record(colors: rgba(split), mask: mask, width: 4, at: Double(frame) / 15, milliseconds: 25)
        }
        let metrics = try values.finish()
        #expect(metrics.usableFrames == 6)
        #expect(metrics.quality == 75)
        #expect(metrics.flicker == 0)
        #expect(metrics.score(targetFrameRate: 30) == 75)
        #expect(metrics.score(targetFrameRate: 60) == 70)
    }

    @Test func aBlankRunCannotDiluteFlickerInValidPairs() throws {
        var values = ModelComparisonMetrics.Accumulator()
        var moving = split
        moving.swapAt(0, 15)
        let blank = [UInt8](repeating: 0, count: split.count)
        for (frame, mask) in [split, moving, blank, blank, blank, blank, split, split].enumerated() {
            try values.record(colors: rgba(split), mask: mask, width: 4, at: Double(frame) / 15, milliseconds: 10)
        }
        let metrics = try values.finish()
        // Two pixels change out of 32 comparable pixels across the two valid transitions.
        #expect(metrics.flicker == 6.25)
        #expect(metrics.score(targetFrameRate: 30) == 0.5 * metrics.quality + 10)
    }

    @Test func missingStationaryEvidenceAndMalformedFramesAreNotRanked() throws {
        var values = ModelComparisonMetrics.Accumulator()
        for index in 0..<4 {
            try values.record(colors: rgba(split), mask: split, width: 4, at: Double(index), milliseconds: 10)
        }
        #expect(try values.finish().flicker == nil)
        #expect(try values.finish().score(targetFrameRate: 30) == nil)
        #expect(throws: ModelComparisonError.self) {
            try values.record(colors: [0], mask: split, width: 4, at: 1.5, milliseconds: 1)
        }
        #expect(throws: ModelComparisonError.self) {
            try values.record(colors: rgba(split), mask: split, width: 0, at: .nan, milliseconds: 0)
        }
    }

    @Test func comparisonCopiesExistingProfilesAndDefaultsWithoutReplacingThem() {
        let custom = InstalledSegmentationModel(id: "a", catalogID: "u2netp", name: "Klein",
                                                modelURL: URL(fileURLWithPath: "/tmp/a.mlmodelc"))
        let candidate = ModelComparison.Candidate.installed(custom)
        var config = SegmentationConfiguration()
        let proposed = candidate.configuration(from: config)
        #expect(proposed.maskSettings == .detailed)
        #expect(config.provider == .apple && config.customModelURL == nil)
        config = proposed
        config.maskSettings = .cleanEdges
        config.inferenceSettings.computeUnits = .cpuOnly
        let other = ModelComparison.Candidate.objects.configuration(from: config)
        #expect(other.provider == .appleObjects)
        #expect(candidate.configuration(from: other) == config)
    }

    @Test func comparisonInputsTrackEffectiveProfilesAndTargetButIgnoreSelection() {
        let model = InstalledSegmentationModel(id: "a", catalogID: "u2netp", name: "Klein",
            modelURL: FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).mlmodelc"))
        func inputs(_ configuration: SegmentationConfiguration, fps: Int = 30) -> ModelComparison.Inputs {
            .init(configuration: configuration, models: [model], targetFrameRate: fps)
        }
        let original = inputs(.init())
        var selected = ModelComparison.Candidate.installed(model).configuration(from: .init())
        #expect(inputs(selected) == original)
        #expect(inputs(.init(provider: .appleObjects)) == original)
        #expect(inputs(.init(), fps: 60) != original)
        #expect(ModelComparison.Inputs(configuration: .init(), models: [], targetFrameRate: 30) != original)

        selected.inferenceSettings = .init(computeUnits: .cpuOnly, inputScaling: .aspectFit)
        selected.provider = .apple
        #expect(inputs(selected) != original)
        selected.inferenceProfiles.removeAll()
        selected.maskProfiles[model.modelURL.lastPathComponent] = .cleanEdges
        #expect(inputs(selected) != original)
        selected.maskProfiles.removeAll()
        selected.maskProfiles["uninstalled.mlmodelc"] = .detailed
        #expect(inputs(selected) == original)
        selected.maskSettings = .balanced
        #expect(inputs(selected) != original)
        selected.maskProfiles.removeAll()
        selected.appleSettings.quality = .fast
        #expect(inputs(selected) != original)
        selected.appleSettings = .init()
        selected.appleAccessories.enabled = false
        #expect(inputs(selected) != original)
    }

    @Test func comparisonInputsDetectReplacingAPackageAtTheSameURL() throws {
        let files = FileManager.default
        let root = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? files.removeItem(at: root) }
        let url = root.appendingPathComponent("test.mlmodelc")
        let model = InstalledSegmentationModel(id: "test", catalogID: nil, name: "Test", modelURL: url)
        func inputs() -> ModelComparison.Inputs {
            .init(configuration: .init(), models: [model], targetFrameRate: 30)
        }
        try files.createDirectory(at: url, withIntermediateDirectories: true)
        let before = inputs()
        #expect(before == inputs())
        try files.moveItem(at: url, to: root.appendingPathComponent("old.mlmodelc"))
        #expect(before != inputs())
        try files.createDirectory(at: url, withIntermediateDirectories: false)
        #expect(before != inputs())
    }

    @Test func recommendationDependsOnTargetAndExcludesInvalidResults() {
        func entry(_ candidate: ModelComparison.Candidate, quality: Double, fps: Double,
                   usable: Int = 24) -> ModelComparison.Entry {
            let metrics = ModelComparisonMetrics(frames: 24, usableFrames: usable, quality: quality, flicker: 0,
                                                  framesPerSecond: fps, latencyMilliseconds: 1000 / fps)
            return .init(candidate: candidate, result: .success(.init(metrics: metrics, masks: [])))
        }
        let detailed = entry(.person, quality: 90, fps: 30)
        let quick = entry(.objects, quality: 80, fps: 60)
        let unusable = entry(.objects, quality: 100, fps: 120, usable: 3)
        let failure = ModelComparison.Entry(candidate: .person, result: .failure(ModelComparisonError.invalidSample))
        func winner(_ target: Int, _ entries: [ModelComparison.Entry]) -> ModelComparison.Candidate? {
            ModelComparison(targetFrameRate: target, sampleCount: 24, examples: [], entries: entries).recommendation
        }
        #expect(winner(30, [detailed, quick]) == .person)
        #expect(winner(60, [detailed, quick]) == .objects)
        #expect(winner(60, [detailed, unusable]) == .person)
        #expect(winner(60, [failure, unusable]) == nil)
    }

    @Test func samplingStaysInRangeAndCoversLongClips() throws {
        for duration in [0.1, 0.8, 1.6, 6, 3_600] {
            let times = try ModelComparisonRunner.sampleTimes(duration: duration)
            #expect(times.count == 24 && times[0] == 0)
            #expect(zip(times, times.dropFirst()).allSatisfy { $0 < $1 })
            #expect(times.last! < duration && times.last! >= duration - 0.067)
            #expect(abs(times[12] - duration / 2) < 0.00001)
        }
        for invalid in [0.0, -1.0, .nan, .infinity] {
            #expect(throws: ModelComparisonError.self) { try ModelComparisonRunner.sampleTimes(duration: invalid) }
        }
    }

    @Test func localClipsOnlyAndCancellationBeforeOpeningFiles() async throws {
        let remote = try #require(URL(string: "https://example.invalid/clip.mov"))
        let runner = ModelComparisonRunner()
        await #expect(throws: ModelComparisonError.self) {
            try await runner.compare(clip: remote, configuration: .init(), models: [], store: nil, targetFrameRate: 30)
        }
        let cancelled = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await runner.compare(clip: remote, configuration: .init(), models: [], store: nil, targetFrameRate: 30)
        }
        await #expect(throws: CancellationError.self) { try await cancelled.value }
    }

    @Test func generatedVideoTestsBothAppleProvidersAndRealCoreMLWithoutChangingTheSelection() async throws {
        let fixture = try CustomModelFixture.make()
        defer { fixture.remove() }
        let store = try SegmentationModelStore(root: fixture.directory.appendingPathComponent("Library"))
        _ = try store.importModel(from: fixture.compiled, displayName: "Test")
        let model = try #require(try store.installedModels().first)
        let selected = SegmentationConfiguration()
        try store.save(selected)

        let video = fixture.directory.appendingPathComponent("test.mov")
        try await writeClip(at: video)
        let missing = InstalledSegmentationModel(id: UUID().uuidString, catalogID: nil, name: "Fehlt",
                                                 modelURL: fixture.directory.appendingPathComponent("missing.mlmodelc"))
        let log = ProgressLog()
        let inference = ModelInferenceSettings(computeUnits: .cpuOnly, inputScaling: .aspectFit)
        let measured = SegmentationConfiguration(inferenceProfiles: [model.modelURL.lastPathComponent: inference])
        let inputs = ModelComparison.Inputs(configuration: measured, models: [model], targetFrameRate: 30)
        let comparison = try await confirmation("Validate the measured profile exactly once") { validated in
            let checkedStore = try SegmentationModelStore(root: store.directory) { url, settings in
                #expect(url == model.modelURL)
                #expect(settings == inference)
                validated()
                try CustomForegroundSegmenter.validate(modelURL: url, settings: settings)
            }
            return try await ModelComparisonRunner().compare(clip: video, configuration: measured,
                models: [missing, model], store: checkedStore, targetFrameRate: 30) { progress, _ in
                log.updates.append(progress)
            }
        }
        let updates = await log.updates
        #expect(updates.first == 0 && updates.last == 1)
        #expect(updates == updates.sorted())
        #expect(comparison.entries.map(\.candidate) == [.person, .objects, .installed(missing), .installed(model)])
        for apple in comparison.entries.prefix(2) {
            switch apple.result {
            case .success(let value):
                #expect(value.metrics.frames == comparison.sampleCount)
                #expect(value.masks.count == comparison.examples.count)
            case .failure(let error):
                // Vision can be unavailable on virtualized Macs. The per-model error must still be visible.
                #expect(!error.localizedDescription.isEmpty)
                #expect(comparison.recommendation != apple.candidate)
            }
        }
        #expect(comparison.entries[2].measurement == nil)
        #expect(comparison.examples.count == 3)
        #expect(comparison.sampleCount == 8)
        #expect(comparison.examples.map(\.time) == [0, 4.0 / 15, 7.0 / 15])
        let custom = try #require(comparison.entries[3].measurement)
        #expect(custom.masks.count == comparison.examples.count)
        #expect(custom.metrics.frames == comparison.sampleCount)
        #expect(custom.metrics.framesPerSecond > 0 && custom.metrics.latencyMilliseconds > 0)
        #expect(custom.metrics.quality > 0 && custom.metrics.flicker != nil)
        #expect(comparison.recommendation != nil)
        #expect(try store.load() == selected)
        #expect(ModelComparison.Inputs(configuration: measured, models: [model], targetFrameRate: 30) == inputs)
    }

    @Test func aShortClipCannotInflateItsFrameCountAndReadingCanBeCancelled() async throws {
        let clip = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).mov")
        defer { try? FileManager.default.removeItem(at: clip) }
        try await writeClip(at: clip, frameCount: 2)
        let runner = ModelComparisonRunner()
        await #expect(throws: ModelComparisonError.tooShort) {
            try await runner.compare(clip: clip, configuration: .init(), models: [], store: nil, targetFrameRate: 30)
        }
        let cancelled = Task {
            try await runner.compare(clip: clip, configuration: .init(), models: [], store: nil, targetFrameRate: 30) {
                fraction, _ in
                if fraction > 0 { withUnsafeCurrentTask { $0?.cancel() } }
            }
        }
        await #expect(throws: CancellationError.self) { try await cancelled.value }
    }

    private func writeClip(at url: URL, frameCount: Int = 8) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.jpeg, AVVideoWidthKey: 256, AVVideoHeightKey: 144
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
        try #require(writer.canAdd(input))
        writer.add(input)
        try #require(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        let pool = try VideoBuffers.makePool(width: 256, height: 144)
        let context = CIContext()
        for index in 0..<frameCount {
            let pixels = try VideoBuffers.makePixelBuffer(from: pool)
            let white = CIImage(color: .white).cropped(to: CGRect(x: 0, y: 0, width: 128, height: 144))
            context.render(white.composited(over: CIImage(color: .black)), to: pixels)
            let deadline = ContinuousClock.now + .seconds(5)
            while !input.isReadyForMoreMediaData && ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(5))
            }
            try #require(input.isReadyForMoreMediaData)
            try #require(adaptor.append(pixels, withPresentationTime: CMTime(value: Int64(index), timescale: 15)))
        }
        input.markAsFinished()
        await writer.finishWriting()
        try #require(writer.status == .completed)
    }
}
