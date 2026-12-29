import AppKit
import AVFoundation
import Combine
import Foundation

/// Exercises the app controllers with simulated cameras and an isolated image and model library.
@MainActor
enum VerifyCameraScenes {
    static func run() async throws {
        let fixture = try CustomModelFixture.make()
        defer { fixture.remove() }
        let suite = "de.bettercam.scenes.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let desk = CameraChoice(id: "desk", name: "Schreibtisch")
        let stage = CameraChoice(id: "stage", name: "Bühne")
        try await checkDelayedSessionError()
        let session = SimulatedCameraSession()
        let roomStore = RoomProfileStore(directory: fixture.directory.appendingPathComponent("Rooms"))
        let camera = CameraModel(defaults: defaults, cameras: [desk, stage], session: session, roomStore: roomStore)
        camera.observeSessionErrors()
        let models = try SegmentationModelStore(root: fixture.directory.appendingPathComponent("Segmentation"))
        guard let modelURL = try models.importModel(from: fixture.compiled, displayName: "Testmaske").customModelURL else {
            throw SegmentationModelStoreError.missingCustomModel
        }
        let settings = SegmentationSettingsModel(store: models, defaults: defaults)
        let client = CodexBackgroundClient { _ in preconditionFailure("A scene must never connect to Codex") }
        let backgrounds = BackgroundModel(store: .init(directory: fixture.directory), defaults: defaults, client: client)
        let store = CameraSceneStore(directory: fixture.directory)
        let editor = CameraSceneModel(camera: camera, backgrounds: backgrounds, settings: settings, store: store)

        guard let context = CGContext(data: nil, width: 16, height: 9, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue),
              let image = context.makeImage(),
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            throw BackgroundError.message("Das Szenenbild konnte nicht erstellt werden.")
        }
        camera.applyBackground(image, name: "Temporär")
        precondition(!editor.save(name: "Ungesichert") && editor.scenes.isEmpty)
        let source = fixture.directory.appendingPathComponent("Studio.png")
        try png.write(to: source)
        await backgrounds.importBackground(source, camera: camera)
        guard let entry = backgrounds.library.contents.images.first else { throw CameraSceneError.image }
        try FileManager.default.removeItem(at: source)

        camera.selectedCameraID = stage.id
        precondition(camera.rooms.save(id: nil, name: "Bühnenraum", reference: nil))
        camera.outputConfiguration = .init(resolution: .hd720, frameRate: 60)
        camera.gestureConfiguration.enabled = true
        camera.assignReaction(nil, to: .peace)
        let stroke = KeepStroke(points: [.init(x: 0.4, y: 0.6)], radius: 0.025)
        camera.addKeepStroke(stroke)
        settings.updateMaskSettings(.cleanEdges)
        settings.updateInferenceSettings(.init(computeUnits: .cpuOnly, inputScaling: .aspectFit))
        precondition(editor.save(name: "  Vortrag  "))
        let talk = editor.scenes[0]
        precondition(talk.name == "Vortrag" && talk.backgroundID == entry.id)
        precondition(!editor.save(name: "VORTRAG") && editor.scenes == [talk])

        camera.selectedCameraID = desk.id
        camera.gestureConfiguration = .init()
        camera.backgroundEnabled = false
        settings.updateMaskSettings(.balanced)
        settings.apply(.wholeSetup)
        settings.updateAppleAccessories(.init(mode: .person, enabled: false))
        precondition(editor.save(name: "Zweite Szene"))
        let second = editor.scenes[1].id
        camera.outputConfiguration = .init(resolution: .qhd1440, frameRate: 24)
        precondition(editor.save(name: "Zweite Szene", replacing: second))
        precondition(!editor.rename(second, to: " Vortrag "))
        precondition(editor.rename(second, to: " Büro "))
        editor.move(second, by: -1)
        let scenes = CameraSceneModel(camera: camera, backgrounds: backgrounds, settings: settings, store: store)
        let office = scenes.scenes[0]
        precondition(scenes.scenes == [office, talk] && office.id == second && office.name == "Büro")
        precondition(office.output == camera.outputConfiguration && office.backgroundID == nil && office.keepStrokes.isEmpty)

        // These global settings changed after both scenes were saved.
        camera.automaticPrivacy = true
        camera.absenceDelay = .short
        camera.adaptivePowerSaving = true
        camera.previewMask = true
        await scenes.activate(talk.id)
        precondition(scenes.error == nil && scenes.lastApplied == talk && !scenes.isSwitching)
        precondition(camera.selectedCameraID == stage.id && camera.outputConfiguration == talk.output)
        precondition(camera.rooms.selected?.name == "Bühnenraum")
        precondition(camera.keepStrokes == [stroke] && camera.gestureConfiguration.enabled)
        precondition(camera.gestureConfiguration.reaction(for: .peace) == nil)
        precondition(camera.backgroundEnabled && camera.backgroundLibraryID == entry.id && camera.backgroundName == entry.name)
        precondition(settings.configuration.customModelURL == modelURL)
        precondition(CameraScene.Recognition(settings.configuration) == talk.recognition)
        precondition(camera.automaticPrivacy && camera.privacy.coversCamera && camera.absenceDelay == .short)
        precondition(camera.adaptivePowerSaving && camera.previewMask && !camera.isRunning)
        let relaunched = CameraModel(defaults: defaults, cameras: [desk, stage], roomStore: roomStore)
        precondition(relaunched.selectedCameraID == stage.id && relaunched.outputConfiguration == talk.output)
        precondition(relaunched.gestureConfiguration == talk.gestures && relaunched.automaticPrivacy)

        await scenes.activate(office.id)
        precondition(scenes.error == nil && CameraScene.Recognition(settings.configuration) == office.recognition)
        precondition(settings.configuration.maskProfiles[modelURL.lastPathComponent] == .cleanEdges)
        precondition(scenes.deletionWarning { $0.backgroundID == entry.id }.contains(talk.name))
        precondition(scenes.deletionWarning { $0.recognition.modelFile == modelURL.lastPathComponent }.contains(talk.name))
        precondition(scenes.deletionWarning { _ in false }.isEmpty)

        // A live scene with the same format keeps the session. A change of device
        // starts the new session before publishing success or committing its profile.
        camera.startPreview(.mainWindow)
        while camera.isBusy { await Task.yield() }
        precondition(camera.isRunning)
        await scenes.activate(office.id)
        await scenes.activate(talk.id)
        precondition(camera.isRunning && camera.selectedCameraID == stage.id && scenes.lastApplied == talk)
        await scenes.activate(office.id)
        let started = await session.starts
        precondition(started.map(\.id) == [desk.id, stage.id, desk.id])
        precondition(started.map(\.format) == [office.output, talk.output, office.output])
        let previous = settings.configuration
        let revision = camera.backgroundRevision
        func checkOffice() throws {
            let persisted = try models.load()
            precondition(!scenes.isSwitching && !settings.isBusy && !camera.isBusy && scenes.lastApplied == office)
            precondition(camera.selectedCameraID == desk.id && camera.outputConfiguration == office.output)
            precondition(camera.rooms.cameraID == desk.id && camera.rooms.selected == nil)
            precondition(camera.keepStrokes.isEmpty && camera.gestureConfiguration == office.gestures)
            precondition(!camera.backgroundEnabled && camera.backgroundLibraryID == nil && camera.backgroundName == nil)
            precondition(camera.backgroundRevision == revision && camera.automaticPrivacy && camera.privacy.coversCamera)
            precondition(settings.configuration == previous && persisted == previous)
            let saved = CameraModel(defaults: defaults, cameras: [desk, stage], roomStore: roomStore)
            precondition(saved.selectedCameraID == desk.id && saved.outputConfiguration == office.output)
            precondition(saved.gestureConfiguration == office.gestures && saved.automaticPrivacy)
        }
        try checkOffice()

        // A runtime error emitted during start is part of that attempt. It must not
        // stop the restored source, even if the device returns without throwing.
        await session.refuseNext(1, notificationOnly: true)
        await scenes.activate(talk.id)
        let restored = await session.starts
        precondition(restored.count == started.count + 2)
        precondition(restored.suffix(2).map(\.id) == [stage.id, desk.id])
        precondition(camera.isRunning && scenes.error != nil)
        try checkOffice()

        // Cancel after activation starts, before the background worker reads the file.
        let cancellation = scenes.$switchingID.filter { $0 == talk.id }.prefix(1).sink { _ in
            withUnsafeCurrentTask { $0?.cancel() }
        }
        await Task { await scenes.activate(talk.id) }.value
        cancellation.cancel()
        precondition(scenes.error == nil)
        try checkOffice()

        // Simulate a manual edit during model validation without relying on timing.
        let edit = settings.$isPreparingScene.filter { $0 }.prefix(1).sink { _ in camera.addKeepStroke(stroke) }
        await scenes.activate(talk.id)
        edit.cancel()
        precondition(scenes.error?.contains(CameraSceneError.changed.localizedDescription) == true)
        precondition(camera.keepStrokes == [stroke])
        camera.undoKeepStroke()
        try checkOffice()
        let afterConflict = await session.starts
        precondition(afterConflict.count == restored.count && camera.isRunning)

        let disconnected = CameraModel(defaults: defaults, cameras: [desk], roomStore: roomStore)
        let unavailable = CameraSceneModel(camera: disconnected, backgrounds: backgrounds, settings: settings, store: store)
        await unavailable.activate(talk.id)
        precondition(unavailable.error?.contains(stage.name) == true && unavailable.lastAppliedID == nil)
        precondition(disconnected.selectedCameraID == desk.id && disconnected.outputConfiguration == office.output)
        try checkOffice()

        // Force a write failure at commit time, after the image and model passed validation.
        let manifest = models.directory.appendingPathComponent("configuration.json")
        let backup = fixture.directory.appendingPathComponent("previous.json")
        try FileManager.default.moveItem(at: manifest, to: backup)
        try FileManager.default.createDirectory(at: manifest, withIntermediateDirectories: false)
        await scenes.activate(talk.id)
        precondition(scenes.error != nil)
        try FileManager.default.removeItem(at: manifest)
        try FileManager.default.moveItem(at: backup, to: manifest)
        try checkOffice()
        let afterFailure = await session.starts
        precondition(afterFailure.count == restored.count + 2 && afterFailure.last?.id == desk.id && camera.isRunning)

        // A trashed image is still on disk, but cannot be activated through a saved scene.
        precondition(backgrounds.library.edit([entry.id], camera: camera) { $0.isTrashed = true })
        await scenes.activate(talk.id)
        precondition(scenes.error?.contains(CameraSceneError.image.localizedDescription) == true)
        try checkOffice()
        precondition(backgrounds.library.edit([entry.id], camera: camera) { $0.isTrashed = false })
        let storedImage = try backgrounds.library.validatedImageURL(entry)
        try png.prefix(png.count / 2).write(to: storedImage)
        await scenes.activate(talk.id)
        precondition(scenes.error?.contains(CameraSceneError.image.localizedDescription) == true)
        try checkOffice()
        try Data("invalid PNG".utf8).write(to: storedImage)
        await scenes.activate(talk.id)
        precondition(scenes.error?.contains(CameraSceneError.image.localizedDescription) == true)
        try checkOffice()
        try FileManager.default.removeItem(at: storedImage)
        await scenes.activate(talk.id)
        precondition(scenes.error?.contains(CameraSceneError.image.localizedDescription) == true)
        try checkOffice()
        try png.write(to: storedImage)
        // A failed rollback must not keep claiming the camera is running.
        await session.refuseNext(2)
        await scenes.activate(talk.id)
        precondition(!camera.isRunning && camera.error != nil && scenes.lastApplied == office)
        precondition(camera.selectedCameraID == desk.id && settings.configuration == previous)
        camera.startPreview(.mainWindow)
        while camera.isBusy { await Task.yield() }
        try checkOffice()
        try FileManager.default.removeItem(at: modelURL)
        await scenes.activate(talk.id)
        precondition(scenes.error?.contains(SegmentationManagementError.unknownModel.localizedDescription) == true)
        try checkOffice()
        // A genuine interruption of the current session must still stop the camera.
        NotificationCenter.default.post(name: AVCaptureSession.runtimeErrorNotification, object: session.notificationSource)
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        while camera.isBusy { await Task.yield() }
        precondition(!camera.isRunning && camera.error?.contains("unterbrochen") == true)

        scenes.remove(office.id)
        let remaining = try store.load()
        precondition(scenes.lastApplied == nil && scenes.scenes == [talk] && remaining == [talk])
        print("Camera scenes passed persistence, switching, privacy, cancellation and failed activation checks.")
    }

    private static func checkDelayedSessionError() async throws {
        let monitor = CameraSessionMonitor()
        let source = SimulatedCameraSession()
        try await monitor.start(source, deviceID: "previous", configuration: .init())
        guard let delayed = monitor.recordError() else { preconditionFailure("Missing previous session") }
        try await monitor.start(source, deviceID: "restored", configuration: .init())
        guard let current = monitor.recordError() else { preconditionFailure("Missing restored session") }
        precondition(!monitor.isCurrent(delayed) && monitor.isCurrent(current))
        monitor.invalidate()
        precondition(!monitor.isCurrent(current) && monitor.recordError() == nil)
    }
}

private actor SimulatedCameraSession: CameraSession {
    nonisolated var notificationSource: AnyObject { self }
    private(set) var starts: [(id: String, format: OutputConfiguration)] = []
    private var remainingFailures = 0
    private var notificationOnly = false

    func refuseNext(_ count: Int, notificationOnly: Bool = false) {
        remainingFailures = count
        self.notificationOnly = notificationOnly
    }
    func requestAccess() async -> Bool { true }
    func start(deviceID: String, configuration: OutputConfiguration) async throws {
        starts.append((deviceID, configuration))
        if remainingFailures > 0 {
            remainingFailures -= 1
            NotificationCenter.default.post(name: AVCaptureSession.runtimeErrorNotification, object: notificationSource)
            if !notificationOnly { throw CaptureError.startFailed }
        }
    }
    func stop() async {}
}
