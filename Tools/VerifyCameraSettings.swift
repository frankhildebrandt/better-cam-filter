import Combine
import CoreImage
import CoreMedia
import Foundation
import SwiftUI

/// Exercises the real controller and SwiftUI writeback without opening a camera.
@main
enum VerifyCameraSettings {
    @MainActor
    static func main() async throws {
        try await VerifyBackgroundSettings.run()
        try await VerifyCameraScenes.run()
        try await VerifyCapturePolicies.run()
        try await VerifyModelManagement.run()
        try await verifyStoredModelSelection()
        print("A stored Core ML model activates after validation. A damaged copy preserves the current selection.")
        try verifyIndependentStageFeeds()
        print("HyprAvatar feeds remain independent when a socket is unavailable.")
        try await VerifyStageCamera.run()
        print("The stage replaces the webcam for video apps, and the webcam comes back with its source.")
        let defaults = UserDefaults.standard
        let previous = defaults.data(forKey: "outputConfiguration")
        defer {
            if let previous { defaults.set(previous, forKey: "outputConfiguration") }
            else { defaults.removeObject(forKey: "outputConfiguration") }
        }

        let camera = CameraModel()
        var changes = 0
        let observation = camera.objectWillChange.sink { changes += 1 }
        defer { observation.cancel() }
        let binding = Binding(get: { camera.outputConfiguration }, set: { camera.outputConfiguration = $0 })

        binding.frameRate.wrappedValue = 60
        precondition(camera.outputConfiguration.frameRate == 60)
        precondition(CameraModel().outputConfiguration == camera.outputConfiguration)

        for resolution in OutputResolution.allCases {
            binding.resolution.wrappedValue = resolution
            for rate in OutputConfiguration.frameRates {
                binding.frameRate.wrappedValue = rate
                precondition(camera.outputConfiguration == OutputConfiguration(resolution: resolution, frameRate: rate))
                let saved = try JSONDecoder().decode(OutputConfiguration.self,
                                                     from: defaults.data(forKey: "outputConfiguration")!)
                precondition(saved == camera.outputConfiguration)
            }
        }

        binding.frameRate.wrappedValue = -1
        precondition(camera.outputConfiguration.frameRate == 30)
        let beforeUnchangedWrite = changes
        binding.wrappedValue = binding.wrappedValue
        precondition(changes == beforeUnchangedWrite)
        precondition(changes > 0 && changes <= 26)
        print("CameraModel settings: 60 FPS, all formats, persistence, invalid rates and notifications passed.")

        try verifyLibraryEdits()
        print("Library edits preserve the camera background and protect the active image.")
        try verifyQuickList()
        print("Quick list filters, saved choices and fallback after library changes passed.")
        try await verifyRoomLearning()
        print("Empty room capture, reference import, moving accessories and automatic view selection passed.")
        verifyPreviewRendering()
        print("Preview rendering passed for headless output, individual previews and shared previews.")
        verifyAnalysisCadence()
        print("Analysis obeys the selected frame rate after a capture stall.")
        try verifyGesturePreviewOnStartup()
        print("Manual reactions survive delayed and initial frames, and reset on input size changes.")
        try verifyUnsegmentedFramesNeverExposeTheRoom()
        print("Background replacement drops unsegmented frames and stage masks stay out of the color preview.")
    }

    @MainActor
    private static func verifyStoredModelSelection() async throws {
        let fixture = try CustomModelFixture.make()
        defer { fixture.remove() }
        let store = try SegmentationModelStore(root: fixture.directory.appendingPathComponent("Library"))
        let active = try store.importModel(from: fixture.compiled, displayName: "Test")
        let settings = SegmentationSettingsModel(store: store)
        let model = settings.installedModels[0]
        settings.select(.apple)
        let previous = settings.configuration
        precondition(previous.provider == .apple)
        settings.select(model)
        precondition(settings.isBusy && settings.configuration == previous)
        for await checking in settings.$isImporting.values where !checking { break }
        precondition(settings.configuration == active && settings.error == nil)

        settings.select(.apple)
        try FileManager.default.removeItem(at: model.modelURL)
        try FileManager.default.createDirectory(at: model.modelURL, withIntermediateDirectories: false)
        settings.select(model)
        for await checking in settings.$isImporting.values where !checking { break }
        let persisted = try store.load()
        precondition(!settings.isBusy && settings.error != nil)
        precondition(settings.configuration == previous && persisted == previous)
    }

    @MainActor
    private static func verifyIndependentStageFeeds() throws {
        let directory = URL(filePath: "/private/tmp/bettercam-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false,
                                                 attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: directory) }
        let taken = directory.appendingPathComponent("taken")
        let available = directory.appendingPathComponent("available")
        let original = Data("in use".utf8)
        try original.write(to: taken)
        for picturesBlocked in [true, false] {
            let camera = CameraModel()
            camera.startStage(pictures: picturesBlocked ? taken : available, movements: picturesBlocked ? available : taken)
            precondition(camera.stageError?.contains(picturesBlocked ? "Bühne" : "Gesichtstracking") == true)
            precondition(FileManager.default.fileExists(atPath: available.path))
            camera.shutdown()
            precondition(!FileManager.default.fileExists(atPath: available.path))
            let remaining = try Data(contentsOf: taken)
            precondition(remaining == original)
        }
    }

    private static func verifyGesturePreviewOnStartup() throws {
        let processor = FrameProcessor()
        processor.outputConfiguration = OutputConfiguration(resolution: .hd720)
        let color = CIImage(color: .black).cropped(to: processor.outputConfiguration.bounds)
        let first = try VideoBuffers.makePixelBuffer(from: VideoBuffers.makePool(width: 320, height: 180))
        let other = try VideoBuffers.makePixelBuffer(from: VideoBuffers.makePool(width: 640, height: 360))
        func check(_ input: CVPixelBuffer, at tenths: Int64, playing: Bool) throws {
            let frame = AnalyzedFrame(input: input, time: CMTime(value: tenths, timescale: 10),
                                      foreground: color, segmentation: nil)
            let output = try processor.process(frame)
            // Only the rainbow requests a mask. No actual hand analysis or camera is needed.
            precondition(output != nil && processor.reactionsNeedMask == playing)
        }

        processor.previewReaction(.rainbowYay, for: .doubleOpenPalm, at: 1)
        try check(first, at: 9, playing: false)
        try check(first, at: 12, playing: true)
        try check(other, at: 13, playing: false)
        processor.resetGestures()
        processor.previewReaction(.rainbowYay, for: .doubleOpenPalm, at: 2)
        try check(first, at: 22, playing: true)
        try check(first, at: 50, playing: false)
    }

    private static func verifyAnalysisCadence() {
        let analysis = FrameAnalysisStage()
        for rate in OutputConfiguration.frameRates {
            analysis.outputConfiguration = OutputConfiguration(frameRate: rate)
            let interval = 1.0 / Double(rate)
            precondition(analysis.admit(at: 1))
            precondition(!analysis.admit(at: 1 + interval / 2))
            precondition(analysis.admit(at: 1 + interval))
            precondition(analysis.admit(at: 10))
            precondition(!analysis.admit(at: 10 + interval / 2))
            precondition(analysis.admit(at: 10 + interval))
        }
    }

    @MainActor
    private static func verifyQuickList() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let suite = "BetterCamQuickList-\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer {
            try? FileManager.default.removeItem(at: directory)
            defaults.removePersistentDomain(forName: suite)
        }
        let store = BackgroundLibraryStore(directory: directory)
        var folder = BackgroundFolder(name: "Büro")
        _ = try store.update { try $0.saveFolder(folder) }
        for index in 1...11 {
            _ = try store.save(Data([1]), name: "Bild \(index)", folderID: folder.id, isGenerated: index == 2)
        }
        let model = BackgroundLibraryModel(directory: directory, defaults: defaults)
        let camera = CameraModel()
        let first = model.contents.images[0].id
        precondition(model.quickAccess.count == 8)
        model.quickScope = .favorites
        precondition(model.quickAccess.isEmpty)
        precondition(model.edit([first], camera: camera) { $0.isFavorite = true; $0.tags = ["Reise"] })
        precondition(model.quickAccess.map(\.id) == [first])
        model.quickScope = .generated
        precondition(model.quickAccess.map(\.name) == ["Bild 2"])
        model.quickScope = .folder(folder.id)
        folder.name = "Studio"
        precondition(model.update { try $0.saveFolder(folder) })
        let reloaded = BackgroundLibraryModel(directory: directory, defaults: defaults)
        precondition(reloaded.quickScope == .folder(folder.id) && reloaded.quickAccess.count == 11)
        precondition(model.update { $0.removeFolder(folder.id) })
        precondition(model.quickScope == nil && model.quickAccess.count == 8)
        model.quickScope = .tag("Reise")
        precondition(model.quickAccess.map(\.id) == [first])
        precondition(model.edit([first], camera: camera) { $0.isTrashed = true })
        precondition(model.quickScope == nil)
        model.quickScope = .all
        precondition(model.quickAccess.count == 10 && !model.quickAccess.contains { $0.isTrashed })
        precondition(camera.backgroundLibraryID == nil && !camera.backgroundEnabled)
    }

    @MainActor
    private static func verifyLibraryEdits() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = BackgroundLibraryModel(directory: directory)
        let camera = CameraModel()
        let context = CIContext()
        let frame = CIImage(color: .blue).cropped(to: CGRect(x: 0, y: 0, width: 4, height: 4))
        let png = context.pngRepresentation(of: frame, format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())!
        let image = BackgroundImages.Prepared(image: context.createCGImage(frame, from: frame.extent)!, png: png)
        try model.add(image, name: "Studio", activateWith: camera)
        let id = model.contents.images[0].id
        try model.add(image, name: "See", generated: true, activateWith: nil)
        precondition(camera.backgroundLibraryID == id)
        precondition(model.edit([id], camera: camera) { $0.name = "Büro"; $0.isFavorite = true })
        precondition(camera.backgroundName == "Büro" && model.quickAccess.first?.id == id)
        precondition(!model.edit([id], camera: camera) { $0.isTrashed = true })
        precondition(camera.backgroundEnabled && camera.backgroundLibraryID == id)
        camera.backgroundEnabled = false
        precondition(!model.edit([id], camera: camera) { $0.isTrashed = true })
        precondition(camera.backgroundLibraryID == id)
        camera.applyBackground(image.image, name: "Extern")
        precondition(model.edit([id], camera: camera) { $0.isTrashed = true })
        precondition(camera.backgroundLibraryID == nil && model.quickAccess.count == 1)
    }

    private static func verifyUnsegmentedFramesNeverExposeTheRoom() throws {
        let configuration = OutputConfiguration()
        var input: CVPixelBuffer?
        CVPixelBufferCreate(nil, configuration.width, configuration.height, kCVPixelFormatType_32BGRA,
                            [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &input)
        let foreground = CIImage(cvPixelBuffer: input!)
        let mask = CIImage(color: .white).cropped(to: configuration.bounds)
        func frame(_ segmentation: Result<SegmentationAnalysis, any Error>?) -> AnalyzedFrame {
            AnalyzedFrame(input: input!, time: .zero, foreground: foreground, segmentation: segmentation)
        }
        let processor = FrameProcessor()
        processor.outputConfiguration = configuration
        let withoutBackground = try processor.process(frame(nil))
        processor.background = CIImage(color: .blue).cropped(to: configuration.bounds)
        let unsegmented = try processor.process(frame(nil))
        let analyzed = frame(.success(SegmentationAnalysis(primary: mask, supportingPerson: nil, rawPerson: mask)))
        let segmented = try processor.process(analyzed)
        precondition(withoutBackground != nil && unsegmented == nil && segmented != nil)
        precondition(processor.backgroundMask != nil)
        processor.background = nil
        processor.stageEnabled = true
        let stageOnly = try processor.process(analyzed)
        precondition(stageOnly != nil && processor.personMask != nil && processor.backgroundMask == nil)
    }

    private static func verifyPreviewRendering() {
        let bounds = CGRect(x: 0, y: 0, width: 2, height: 2)
        let output = CIImage(color: .red).cropped(to: bounds)
        let mask = CIImage(color: .white).cropped(to: bounds)
        let context = CIContext()
        let colorFrame = context.createCGImage(output, from: bounds)!
        let maskFrame = context.createCGImage(mask, from: bounds)!

        func check(_ visible: Set<PreviewSource>, alternate: CIImage?, main: CGImage?, gestures: CGImage?,
                   renderCount: Int) {
            var count = 0
            let previews = CaptureEngine.renderPreviews(for: visible, alternate: alternate, output: output) { image in
                count += 1
                precondition(image === output || image === mask)
                return image === output ? colorFrame : maskFrame
            }
            precondition(count == renderCount && previews.main === main && previews.gestures === gestures)
        }

        check([], alternate: mask, main: nil, gestures: nil, renderCount: 0)
        check([.mainWindow], alternate: nil, main: colorFrame, gestures: nil, renderCount: 1)
        check([.mainWindow], alternate: mask, main: maskFrame, gestures: nil, renderCount: 1)
        check([.gestures], alternate: mask, main: nil, gestures: colorFrame, renderCount: 1)
        check([.mainWindow, .gestures], alternate: nil, main: colorFrame, gestures: colorFrame, renderCount: 1)
        check([.mainWindow, .gestures], alternate: mask, main: maskFrame, gestures: colorFrame, renderCount: 2)
    }
}
