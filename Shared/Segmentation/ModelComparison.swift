import AVFoundation
import CoreImage
import Foundation

enum ModelComparisonError: LocalizedError {
    case invalidClip, tooShort, invalidSample, unavailableModel

    var errorDescription: String? {
        switch self {
        case .invalidClip: "Wähle eine lokale Videodatei mit einer lesbaren Bildspur."
        case .tooShort: "Für den Vergleich braucht der Clip mindestens drei verschiedene Videoframes."
        case .invalidSample: "Ein Einzelbild oder seine Maske konnte nicht verarbeitet werden."
        case .unavailableModel: "Die Modellkopie ist nicht mehr verfügbar. Bitte prüfe die Modellverwaltung."
        }
    }
}

struct ModelComparison: Sendable {
    enum Candidate: Equatable, Identifiable, Sendable {
        case person, objects, installed(InstalledSegmentationModel)

        static func all(in models: [InstalledSegmentationModel]) -> [Self] {
            [.person, .objects] + models.map(Self.installed)
        }

        var id: String {
            switch self {
            case .person: "apple"
            case .objects: "appleObjects"
            case .installed(let model): "installed.\(model.id)"
            }
        }

        var name: String {
            switch self {
            case .person: "Apple Vision · Person"
            case .objects: SegmentationProvider.appleObjects.title
            case .installed(let model): model.name
            }
        }

        func configuration(from saved: SegmentationConfiguration) -> SegmentationConfiguration {
            var result = saved
            switch self {
            case .person: result.provider = .apple
            case .objects: result.provider = .appleObjects
            case .installed(let model):
                result.provider = .custom
                result.customModelURL = model.modelURL
                result.customModelName = model.name
                if !result.hasMaskSettings {
                    result.maskSettings = SegmentationModelCatalog.defaultMaskSettings(for: model.catalogID)
                }
            }
            return result
        }
    }

    /// Compare effective profiles, including catalog defaults. Selecting another candidate alone
    /// does not change the comparison, but repairing a package at its existing URL does.
    struct Inputs: Equatable, Sendable {
        private struct Profile: Equatable, Sendable {
            let candidate: Candidate
            let mask: CustomMaskSettings
            let inference: ModelInferenceSettings?
            let revision: ModelPackageRevision?
        }

        let targetFrameRate: Int
        private let apple: AppleRecognitionSettings
        private let accessories: AppleAccessorySelection
        private let profiles: [Profile]

        init(configuration: SegmentationConfiguration, models: [InstalledSegmentationModel], targetFrameRate: Int) {
            self.targetFrameRate = targetFrameRate
            apple = configuration.appleSettings
            accessories = configuration.appleAccessories
            profiles = Candidate.all(in: models).map { candidate in
                let effective = candidate.configuration(from: configuration)
                if case .installed(let model) = candidate {
                    return Profile(candidate: candidate, mask: effective.maskSettings,
                                   inference: effective.inferenceSettings, revision: try? ModelPackageRevision(model))
                }
                return Profile(candidate: candidate, mask: effective.maskSettings, inference: nil, revision: nil)
            }
        }
    }

    struct Measurement: Sendable {
        let metrics: ModelComparisonMetrics
        let masks: [CGImage]
    }

    struct Entry: Identifiable, Sendable {
        let candidate: Candidate
        let result: Result<Measurement, any Error>
        var id: String { candidate.id }
        var measurement: Measurement? { try? result.get() }
    }

    let targetFrameRate: Int
    let sampleCount: Int
    let examples: [(time: Double, image: CGImage)]
    let entries: [Entry]

    var recommendation: Candidate? {
        entries.compactMap { entry -> (Candidate, Double)? in
            guard let score = entry.measurement?.metrics.score(targetFrameRate: targetFrameRate) else { return nil }
            return (entry.candidate, score)
        }.max { $0.1 < $1.1 }?.0
    }
}

/// A separate worker owns its Vision requests, Core ML model and rendering context.
/// It has no connection to the camera, Codex or the live segmentation pipeline.
actor ModelComparisonRunner {
    typealias Progress = @MainActor @Sendable (Double, String) -> Void
    private let context = CIContext(options: [.cacheIntermediates: false])
    private let bounds = OutputConfiguration(resolution: .hd720).bounds
    private let grid = CGRect(x: 0, y: 0, width: 160, height: 90)
    private let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

    private struct Frame {
        let image: CGImage
        let colors: [UInt8]
        let time: Double
    }

    func compare(clip: URL, configuration: SegmentationConfiguration, models: [InstalledSegmentationModel],
                 store: SegmentationModelStore?, targetFrameRate: Int,
                 progress: Progress = { _, _ in }) async throws -> ModelComparison {
        let frames = try await read(clip, progress: progress)
        let examples = [0, frames.count / 2, frames.count - 1]
        let originals = try examples.map { index in
            let frame = frames[index]
            return (time: frame.time, image: try thumbnail(CIImage(cgImage: frame.image)))
        }
        let candidates = ModelComparison.Candidate.all(in: models)
        var entries: [ModelComparison.Entry] = []
        for (index, candidate) in candidates.enumerated() {
            try Task.checkCancellation()
            func fraction(_ frame: Int) -> Double {
                let completed = index * frames.count + frame
                return 0.2 + 0.8 * (Double(completed) / Double(frames.count * candidates.count))
            }
            await progress(fraction(0), "\(candidate.name) wird vorbereitet …")
            try Task.checkCancellation()
            do {
                let effective = candidate.configuration(from: configuration)
                if case .installed(let model) = candidate {
                    guard let store else { throw ModelComparisonError.unavailableModel }
                    try store.validate(model, settings: effective.inferenceSettings)
                }
                let measurement = try await measure(frames, examples: examples, configuration: effective) { frame in
                    await progress(fraction(frame), "\(candidate.name) · Bild \(frame) von \(frames.count)")
                }
                entries.append(.init(candidate: candidate, result: .success(measurement)))
            } catch {
                try Task.checkCancellation()
                entries.append(.init(candidate: candidate, result: .failure(error)))
            }
        }
        try Task.checkCancellation()
        await progress(1, "Vergleich abgeschlossen")
        return ModelComparison(targetFrameRate: targetFrameRate, sampleCount: frames.count,
                               examples: originals, entries: entries)
    }

    /// Three short bursts keep adjacent frames useful for flicker estimates even on long clips.
    static func sampleTimes(duration: Double) throws -> [Double] {
        guard duration.isFinite, duration > 0 else { throw ModelComparisonError.invalidClip }
        let step = min(1.0 / 15, duration / 24)
        return [0, (duration - 8 * step) / 2, duration - 8 * step].flatMap { start in
            (0..<8).map { start + Double($0) * step }
        }
    }

    private func read(_ url: URL, progress: Progress) async throws -> [Frame] {
        try Task.checkCancellation()
        guard url.isFileURL else { throw ModelComparisonError.invalidClip }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let asset = AVURLAsset(url: url, options: [AVURLAssetReferenceRestrictionsKey: AVAssetReferenceRestrictions.forbidAll.rawValue])
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw ModelComparisonError.invalidClip
        }
        let range = try await track.load(.timeRange)
        let times = try Self.sampleTimes(duration: range.duration.seconds)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: bounds.width, height: bounds.width)
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero

        var frames: [Frame] = []
        for (index, time) in times.enumerated() {
            try Task.checkCancellation()
            await progress(0.2 * (Double(index) / Double(times.count)), "Lese Videoclip …")
            let request = CMTimeAdd(range.start, CMTime(seconds: time, preferredTimescale: 60_000))
            let (image, actual) = try await generator.image(at: request)
            try Task.checkCancellation()
            let timestamp = actual.seconds - range.start.seconds
            guard timestamp.isFinite, timestamp > (frames.last?.time ?? -.infinity) else { continue }
            let frame = try autoreleasepool {
                let scaled = FrameComposition.aspectFill(CIImage(cgImage: image), in: bounds)
                guard let bitmap = context.createCGImage(scaled, from: bounds, format: .RGBA8, colorSpace: colorSpace) else {
                    throw ModelComparisonError.invalidSample
                }
                var colors = [UInt8](repeating: 0, count: Int(grid.width * grid.height) * 4)
                context.render(FrameComposition.alignMask(CIImage(cgImage: bitmap), to: grid), toBitmap: &colors,
                               rowBytes: Int(grid.width) * 4, bounds: grid, format: .RGBA8, colorSpace: colorSpace)
                return Frame(image: bitmap, colors: colors, time: timestamp)
            }
            frames.append(frame)
        }
        guard frames.count >= 3 else { throw ModelComparisonError.tooShort }
        return frames
    }

    private func thumbnail(_ image: CIImage) throws -> CGImage {
        guard let bitmap = context.createCGImage(FrameComposition.alignMask(image, to: grid), from: grid,
                                                 format: .RGBA8, colorSpace: colorSpace) else {
            throw ModelComparisonError.invalidSample
        }
        return bitmap
    }

    private func measure(_ frames: [Frame], examples: [Int], configuration: SegmentationConfiguration,
                         update: (Int) async -> Void) async throws -> ModelComparison.Measurement {
        let segmenter = ForegroundSegmenter(context: context)
        segmenter.configuration = configuration
        let width = Int(bounds.width), height = Int(bounds.height)
        var alpha = [UInt8](repeating: 0, count: width * height)
        var accumulator = ModelComparisonMetrics.Accumulator()
        var masks: [CGImage] = []

        // Prime model loading and CI kernels outside the timing, then start a clean sequence.
        for index in -1..<frames.count {
            try Task.checkCancellation()
            let frame = frames[max(0, index)]
            if index == 0 || (index > 0 && frame.time - frames[index - 1].time > 0.2) { segmenter.reset() }
            let input = CIImage(cgImage: frame.image)
            let start = DispatchTime.now().uptimeNanoseconds
            let mask = try segmenter.mask(for: input, time: frame.time)
            context.render(mask, toBitmap: &alpha, rowBytes: width, bounds: bounds, format: .L8, colorSpace: nil)
            let elapsed = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
            guard index >= 0 else { continue }
            var samples = [UInt8]()
            samples.reserveCapacity(Int(grid.width * grid.height))
            let step = width / Int(grid.width)
            for row in stride(from: step / 2, to: height, by: step) {
                for col in stride(from: step / 2, to: width, by: step) { samples.append(alpha[row * width + col]) }
            }
            try accumulator.record(colors: frame.colors, mask: samples, width: Int(grid.width),
                                   at: frame.time, milliseconds: elapsed)
            if examples.contains(index) { masks.append(try thumbnail(mask)) }
            await update(index + 1)
        }
        return try ModelComparison.Measurement(metrics: accumulator.finish(), masks: masks)
    }
}
