import Combine
import CoreImage
import Foundation
import SwiftUI

/// Exercises the real controller and SwiftUI writeback without opening a camera.
@main
enum VerifyCameraSettings {
    @MainActor
    static func main() throws {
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

        try verifyBackgroundRestoration()
        print("Last background restored on capture restart, app relaunch and migration.")
        try verifyCachedMask()
        verifyMovingPersonMask()
        verifyPreviewRendering()
        print("Preview rendering passed for headless output, individual previews and shared previews.")
    }

    @MainActor
    private static func verifyBackgroundRestoration() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let domain = UUID().uuidString
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let store = BackgroundProfileStore(directory: directory)
        let backgrounds = BackgroundModel(store: store, defaults: defaults)
        let camera = CameraModel()
        backgrounds.restoreLastBackground(camera: camera)
        camera.activateSelectedBackgroundForCapture()
        precondition(!camera.backgroundEnabled)

        let context = CIContext()
        for (name, color) in [("Studio", CIColor.red), ("Büro", CIColor.blue)] {
            let image = CIImage(color: color).cropped(to: CGRect(x: 0, y: 0, width: 8, height: 8))
            let url = directory.appendingPathComponent(name + ".png")
            try context.writePNGRepresentation(of: image, to: url, format: .RGBA8,
                                               colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)
            backgrounds.importBackground(url, camera: camera)
            precondition(camera.backgroundEnabled && camera.backgroundName == name)
            try FileManager.default.removeItem(at: url)
        }
        let imported = CameraModel()
        BackgroundModel(store: store, defaults: defaults).restoreLastBackground(camera: imported)
        precondition(imported.backgroundEnabled && imported.backgroundName == "Büro")

        let studio = backgrounds.library[1]
        backgrounds.select(studio, camera: camera)
        camera.backgroundEnabled = false
        camera.activateSelectedBackgroundForCapture()
        precondition(camera.backgroundEnabled && camera.backgroundLibraryID == studio.id)

        let relaunched = CameraModel()
        BackgroundModel(store: store, defaults: defaults).restoreLastBackground(camera: relaunched)
        precondition(relaunched.backgroundEnabled && relaunched.backgroundLibraryID == studio.id)
        precondition(relaunched.backgroundName == "Studio")

        defaults.removePersistentDomain(forName: domain)
        let upgraded = CameraModel()
        BackgroundModel(store: store, defaults: defaults).restoreLastBackground(camera: upgraded)
        precondition(upgraded.backgroundEnabled && upgraded.backgroundName == "Büro")
    }

    private static func verifyCachedMask() throws {
        let context = CIContext()
        let weights: [UInt8] = [0, 64, 128, 255]
        let mask = CIImage(bitmapData: Data(weights), bytesPerRow: 4, size: CGSize(width: 4, height: 1),
                           format: .L8, colorSpace: nil)
        let cached = try SegmentationWorker.renderMask(mask, context: context)
        var actual = [UInt8](repeating: 0, count: weights.count)
        context.render(cached, toBitmap: &actual, rowBytes: 4, bounds: mask.extent, format: .L8, colorSpace: nil)
        precondition(zip(actual, weights).allSatisfy { abs(Int($0) - Int($1)) <= 1 })
    }

    private static func verifyMovingPersonMask() {
        let bounds = CGRect(x: 0, y: 0, width: 160, height: 96)
        let black = CIImage(color: .black).cropped(to: bounds)
        func patch(_ x: Int, width: Int) -> CIImage {
            CIImage(color: .white).cropped(to: CGRect(x: x, y: 20, width: width, height: 56))
        }
        let accessory = patch(12, width: 4)
        let old = patch(32, width: 36).composited(over: accessory.composited(over: black))
        let person = patch(80, width: 36).composited(over: black)
        let current = accessory.composited(over: person)
        let mask = MaskMotionCompensator.updatePerson(mask: old, reference: old, current: current, livePerson: person)
        var row = [UInt8](repeating: 0, count: 160)
        CIContext().render(mask, toBitmap: &row, rowBytes: row.count,
                           bounds: CGRect(x: 0, y: 48, width: 160, height: 1), format: .L8, colorSpace: nil)
        // The old position clears, the new position fills, and the static accessory retains its fine detail.
        precondition(row[50] < 5 && row[98] > 250 && row[14] > 250)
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
