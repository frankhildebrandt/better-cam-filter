import Foundation
import Testing
@testable import BetterCamCore

struct CameraSceneTests {
    private let store = CameraSceneStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))

    private func scene(_ name: String, configuration: SegmentationConfiguration = .init(),
                       backgroundID: UUID? = nil, backgroundName: String? = nil,
                       frameRate: Int32 = 25, strokes: [KeepStroke] = []) -> CameraScene {
        var gestures = GestureConfiguration()
        gestures.enabled = true
        gestures.assign(nil, to: .peace)
        return CameraScene(id: UUID(), name: name, cameraID: "external", cameraName: "USB-Kamera",
                           output: .init(resolution: .qhd1440, frameRate: frameRate),
                           backgroundID: backgroundID, backgroundName: backgroundName,
                           recognition: .init(configuration), gestures: gestures, keepStrokes: strokes)
    }

    @Test func namedScenesRetainOrderIDsAndStrokesAcrossReloads() throws {
        defer { try? FileManager.default.removeItem(at: store.directory) }
        #expect(try store.load().isEmpty)
        let stroke = KeepStroke(points: [.zero, CGPoint(x: 0.125, y: 1)], radius: 0.025)
        let studio = scene("Studio", backgroundID: UUID(), backgroundName: "Büro", strokes: [stroke])
        let meeting = scene("Besprechung")
        try store.save([studio, meeting], replacing: [])
        let reloaded = try CameraSceneStore(directory: store.directory).load()
        #expect(reloaded == [studio, meeting])
        #expect(studio.summary.contains("Büro"))
        #expect(meeting.summary.contains("Ohne Hintergrund"))

        try store.save([meeting, studio], replacing: reloaded)
        #expect(throws: CameraSceneError.self) { try store.save([], replacing: reloaded) }
        #expect(try store.load() == [meeting, studio])
    }

    @Test(arguments: SegmentationProvider.allCases)
    func storesOnlyActiveModelProfileAndFilename(provider: SegmentationProvider) throws {
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let file = "\(UUID().uuidString).mlmodelc"
        let url = store.directory.appendingPathComponent("PrivateModels/\(file)")
        var configuration = SegmentationConfiguration(provider: provider, customModelURL: url, customModelName: "Porträt")
        configuration.maskProfiles["unused"] = .detailed
        configuration.inferenceProfiles["unused"] = .init(computeUnits: .cpuAndGPU)
        configuration.maskSettings = .cleanEdges
        configuration.inferenceSettings = .init(computeUnits: .cpuOnly, inputScaling: .aspectFit)
        configuration.appleSettings.quality = .fast
        configuration.appleAccessories.enabled = false
        try store.save([scene("Probe", configuration: configuration)], replacing: [])

        let data = try String(contentsOf: store.file, encoding: .utf8)
        #expect(!data.contains("PrivateModels"))
        #expect(!data.contains("unused"))
        #expect(data.contains(file) == (provider == .custom))
        #expect(data.contains("Porträt") == (provider == .custom))
        let snapshot = try #require(try store.load().first?.recognition)
        #expect(snapshot.modelFile == (provider == .custom ? file : nil))
        let restored = snapshot.configuration
        #expect(restored.provider == provider)
        #expect(restored.maskSettings == configuration.maskSettings)
        #expect(restored.inferenceSettings == configuration.inferenceSettings)
        #expect(restored.appleSettings == configuration.appleSettings)
        #expect(restored.appleAccessories == configuration.appleAccessories)
    }

    @Test func invalidUpdatesCannotReplaceValidScenes() throws {
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let existing = scene("Büro")
        try store.save([existing], replacing: [])
        let original = try Data(contentsOf: store.file)
        var duplicateID = existing
        duplicateID.name = "Andere Szene"
        let invalid = [
            duplicateID, scene("BÜRO"), scene(""), scene(" Leerzeichen "), scene("Mit\nUmbruch"),
            scene(String(repeating: "a", count: 81)), scene("FPS", frameRate: 42),
            scene("Ohne Bild", backgroundName: "Bild"), scene("Ohne Bildnamen", backgroundID: UUID()),
            scene("Ohne Modell", configuration: .init(provider: .custom)),
            scene("Leer", strokes: [.init(points: [], radius: 0.01)]),
            scene("Radius", strokes: [.init(points: [.zero], radius: 0.11)]),
            scene("Außerhalb", strokes: [.init(points: [.init(x: -0.5, y: 0)], radius: 0.01)])
        ]
        for value in invalid {
            #expect(throws: CameraSceneError.self) { try store.save([existing, value], replacing: [existing]) }
            #expect(try Data(contentsOf: store.file) == original)
        }
    }

    @Test func unreadableFutureAndUnsafeManifestsAreNeverOverwritten() throws {
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let file = "\(UUID().uuidString).mlmodelc"
        let model = SegmentationConfiguration(provider: .custom, customModelURL: store.directory.appendingPathComponent(file))
        try store.save([scene("Test", configuration: model)], replacing: [])
        let valid = try String(contentsOf: store.file, encoding: .utf8)
        let invalid = ["{", #"{"version":99,"scenes":[]}"#,
                       valid.replacingOccurrences(of: file, with: "../\(file)"),
                       valid.replacingOccurrences(of: file, with: "/tmp/\(file)")]
        for manifest in invalid {
            let bytes = Data(manifest.utf8)
            try bytes.write(to: store.file)
            #expect(throws: CameraSceneError.self) { try store.load() }
            #expect(throws: CameraSceneError.self) { try store.save([scene("Neu")], replacing: []) }
            #expect(try Data(contentsOf: store.file) == bytes)
        }
    }

    @Test func linkedManifestCannotRedirectSceneStorage() throws {
        let files = FileManager.default
        defer { try? files.removeItem(at: store.directory) }
        try store.save([], replacing: [])
        let other = store.directory.appendingPathComponent("other.json")
        try files.moveItem(at: store.file, to: other)
        let original = try Data(contentsOf: other)
        try files.createSymbolicLink(at: store.file, withDestinationURL: other)
        #expect(throws: CameraSceneError.self) { try store.load() }
        #expect(throws: CameraSceneError.self) { try store.save([scene("Neu")], replacing: []) }
        #expect(try Data(contentsOf: other) == original)
    }
}
