import Combine
import CoreGraphics
import Foundation

@MainActor
final class CameraSceneModel: ObservableObject {
    @Published private(set) var scenes: [CameraScene] = []
    @Published private(set) var switchingID: UUID?
    @Published private(set) var lastAppliedID: UUID?
    @Published private(set) var error: String?
    private let camera: CameraModel
    private let backgrounds: BackgroundModel
    private let settings: SegmentationSettingsModel
    private let store: CameraSceneStore

    init(camera: CameraModel, backgrounds: BackgroundModel, settings: SegmentationSettingsModel,
         store: CameraSceneStore = .applicationStore) {
        self.camera = camera
        self.backgrounds = backgrounds
        self.settings = settings
        self.store = store
        do { scenes = try store.load() }
        catch { self.error = error.localizedDescription }
    }

    var isSwitching: Bool { switchingID != nil }
    var lastApplied: CameraScene? { scenes.first { $0.id == lastAppliedID } }

    func deletionWarning(matching usesAsset: (CameraScene) -> Bool) -> String {
        let matches = scenes.filter(usesAsset)
        guard !matches.isEmpty else { return "" }
        let names = matches.prefix(3).map { "„\($0.name)“" }.joined(separator: ", ")
        let rest = matches.count > 3 ? " und \(matches.count - 3) weitere" : ""
        if matches.count == 1 { return "\n\nDanach kannst du die Szene \(names) erst nach dem Aktualisieren wieder laden." }
        return "\n\nAktualisiere danach die betroffenen Szenen \(names)\(rest), bevor du sie wieder lädst."
    }

    private func checkAvailability() throws {
        if camera.isBusy || settings.isBusy || backgrounds.isGenerating || backgrounds.library.isLoadingImage {
            throw CameraSceneError.busy
        }
    }

    @discardableResult
    private func change(_ update: (inout [CameraScene]) throws -> Void) -> Bool {
        guard !isSwitching else { return false }
        do {
            var next = scenes
            try update(&next)
            try store.save(next, replacing: scenes)
            scenes = next
            error = nil
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }

    @discardableResult
    func save(name: String, replacing id: UUID? = nil) -> Bool {
        change { next in
            try checkAvailability()
            let chosen = camera.cameras.first { $0.id == camera.selectedCameraID }
            guard chosen != nil || camera.selectedCameraID.isEmpty else { throw CaptureError.missingCamera }
            let image = camera.backgroundEnabled ? backgrounds.library.contents.images.first { !$0.isTrashed && $0.id == camera.backgroundLibraryID } : nil
            if camera.backgroundEnabled && image == nil { throw CameraSceneError.unsaved }
            if let image { _ = try backgrounds.library.validatedImageURL(image) }
            let scene = CameraScene(id: id ?? UUID(), name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                                    cameraID: camera.selectedCameraID, cameraName: chosen?.name ?? "Aktuelle Kamera",
                                    output: camera.outputConfiguration, backgroundID: image?.id, backgroundName: image?.name,
                                    recognition: .init(settings.configuration), gestures: camera.gestureConfiguration,
                                    keepStrokes: camera.keepStrokes)
            if let id {
                guard let index = next.firstIndex(where: { $0.id == id }) else { throw CameraSceneError.changed }
                next[index] = scene
            } else {
                next.append(scene)
            }
        }
    }

    @discardableResult
    func rename(_ id: UUID, to name: String) -> Bool {
        change { next in
            guard let index = next.firstIndex(where: { $0.id == id }) else { throw CameraSceneError.changed }
            next[index].name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    func remove(_ id: UUID) {
        if change({ $0.removeAll { $0.id == id } }), lastAppliedID == id { lastAppliedID = nil }
    }

    func move(_ id: UUID, by offset: Int) {
        change { next in
            guard let index = next.firstIndex(where: { $0.id == id }),
                  next.indices.contains(index + offset) else { return }
            next.swapAt(index, index + offset)
        }
    }

    /// Validate every dependency before touching the running configuration. A manual
    /// edit during the asynchronous model check takes precedence over a delayed switch.
    func activate(_ id: UUID) async {
        guard !isSwitching, !Task.isCancelled, let scene = scenes.first(where: { $0.id == id }) else { return }
        switchingID = id
        error = nil
        defer { switchingID = nil }
        do {
            try checkAvailability()
            if !scene.cameraID.isEmpty, !camera.cameras.contains(where: { $0.id == scene.cameraID }) {
                throw CameraSceneError.camera(scene.cameraName)
            }
            let source = camera.selectedCameraID
            let previous = settings.configuration
            let output = camera.outputConfiguration
            let gestures = camera.gestureConfiguration
            let marks = camera.keepStrokes
            let selection = camera.backgroundRevision
            let entry = backgrounds.library.contents.images.first { !$0.isTrashed && $0.id == scene.backgroundID }
            let image: CGImage?
            if scene.backgroundID != nil {
                guard let entry else { throw CameraSceneError.image }
                do { image = try await BackgroundImages.shared.readPNG(backgrounds.library.validatedImageURL(entry)) }
                catch is CancellationError { throw CancellationError() }
                catch { throw CameraSceneError.image }
            } else { image = nil }
            let prepared = try await settings.prepareScene(scene.recognition.configuration)
            try Task.checkCancellation()
            try checkAvailability()
            try await camera.applyScene(scene, image: image, validate: {
                guard camera.selectedCameraID == source, camera.outputConfiguration == output,
                      camera.gestureConfiguration == gestures, camera.keepStrokes == marks,
                      selection == camera.backgroundRevision, previous == settings.configuration,
                      !settings.isBusy, !backgrounds.library.isLoadingImage, !backgrounds.isGenerating else { throw CameraSceneError.changed }
                if let entry { _ = try backgrounds.library.validatedImageURL(entry) }
            }) {
                try settings.applyScene(prepared)
            }
            lastAppliedID = id
        } catch is CancellationError {
            return
        } catch { self.error = "„\(scene.name)“ konnte nicht geladen werden. \(error.localizedDescription)" }
    }
}
