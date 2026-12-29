import Foundation

/// A scene refers to local library entries. It never contains an image, a model path,
/// credentials or the profiles of models that were inactive when the scene was saved.
struct CameraScene: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    var name: String
    let cameraID: String
    let cameraName: String
    let output: OutputConfiguration
    let backgroundID: UUID?
    let backgroundName: String?
    let recognition: Recognition
    let gestures: GestureConfiguration
    let keepStrokes: [KeepStroke]

    struct Recognition: Codable, Equatable, Sendable {
        let provider: SegmentationProvider
        let modelFile: String?
        let modelName: String?
        let mask: CustomMaskSettings
        let inference: ModelInferenceSettings
        let apple: AppleRecognitionSettings
        let accessories: AppleAccessorySelection

        init(_ configuration: SegmentationConfiguration) {
            provider = configuration.provider
            modelFile = provider == .custom ? configuration.customModelURL?.lastPathComponent : nil
            modelName = provider == .custom ? configuration.customModelName : nil
            mask = configuration.maskSettings
            inference = configuration.inferenceSettings
            apple = configuration.appleSettings.sanitized
            accessories = configuration.appleAccessories
        }

        /// The scene stores a filename. Only the model store can resolve it to an installed package.
        var configuration: SegmentationConfiguration {
            let reference = modelFile.map { URL(fileURLWithPath: "/" + $0) }
            var result = SegmentationConfiguration(provider: provider, customModelURL: reference, customModelName: modelName,
                                                   appleSettings: apple, appleAccessories: accessories)
            result.maskSettings = mask
            result.inferenceSettings = inference
            return result
        }
    }

    var summary: String {
        [cameraName, backgroundName ?? "Ohne Hintergrund", recognition.modelName ?? recognition.provider.title]
            .joined(separator: " · ")
    }
}

enum CameraSceneError: LocalizedError {
    case name, duplicate, invalid, changed, busy, image, camera(String), unsaved

    var errorDescription: String? {
        switch self {
        case .name: "Gib einen Szenennamen mit 1 bis 80 Zeichen ein."
        case .duplicate: "Diesen Szenennamen gibt es bereits."
        case .invalid: "Die gespeicherten Szenen sind ungültig. Die Datei bleibt unverändert."
        case .changed: "Die Auswahl hat sich inzwischen geändert. Bitte versuche es erneut."
        case .busy: "Kamera, Modell oder Hintergrund werden gerade aktualisiert. Bitte versuche es gleich noch einmal."
        case .image: "Das Bild der Szene fehlt in der Mediathek oder ist nicht lesbar."
        case .camera(let name): "Die Kamera „\(name)“ ist nicht verfügbar."
        case .unsaved: "Speichere den aktuellen Hintergrund zuerst in der Mediathek."
        }
    }
}

struct CameraSceneStore: Sendable {
    let directory: URL
    var file: URL { directory.appendingPathComponent("Scenes.json") }
    static var applicationStore: Self {
        Self(directory: URL.applicationSupportDirectory.appendingPathComponent("BetterCam", isDirectory: true))
    }

    private struct Collection: Codable {
        let version: Int
        let scenes: [CameraScene]
    }

    func load() throws -> [CameraScene] {
        let files = FileManager.default
        for location in [directory, file] where (try? files.destinationOfSymbolicLink(atPath: location.path)) != nil {
            throw CameraSceneError.invalid
        }
        guard files.fileExists(atPath: file.path) else { return [] }
        let bytes = try Data(contentsOf: file)
        guard let document = try? JSONDecoder().decode(Collection.self, from: bytes), document.version == 1 else {
            throw CameraSceneError.invalid
        }
        try validate(document.scenes)
        return document.scenes
    }

    /// Reject stale writers and unreadable manifests, including files from a newer release.
    func save(_ scenes: [CameraScene], replacing previous: [CameraScene]) throws {
        guard try load() == previous else { throw CameraSceneError.changed }
        try validate(scenes)
        let data = try JSONEncoder().encode(Collection(version: 1, scenes: scenes))
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: file, options: .atomic)
    }

    private func validate(_ scenes: [CameraScene]) throws {
        var ids = Set<UUID>()
        var names = Set<String>()
        for scene in scenes {
            let name = scene.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, name == scene.name, name.count <= 80,
                  name.rangeOfCharacter(from: .controlCharacters) == nil else { throw CameraSceneError.name }
            guard names.insert(name.lowercased()).inserted else { throw CameraSceneError.duplicate }
            guard ids.insert(scene.id).inserted, scene.output == scene.output.sanitized,
                  (scene.backgroundID == nil) == (scene.backgroundName == nil) else { throw CameraSceneError.invalid }
            if scene.recognition.provider == .custom {
                guard let file = scene.recognition.modelFile, file.hasSuffix(".mlmodelc"),
                      UUID(uuidString: String(file.dropLast(".mlmodelc".count))) != nil else { throw CameraSceneError.invalid }
            } else if scene.recognition.modelFile != nil { throw CameraSceneError.invalid }
            for stroke in scene.keepStrokes {
                guard !stroke.points.isEmpty, stroke.radius > 0, stroke.radius <= 0.1,
                      stroke.points.allSatisfy({ (0...1).contains($0.x) && (0...1).contains($0.y) }) else {
                    throw CameraSceneError.invalid
                }
            }
        }
    }
}
