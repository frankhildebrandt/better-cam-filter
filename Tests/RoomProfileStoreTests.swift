import Foundation
import Testing
@testable import BetterCamCore

struct RoomProfileStoreTests {
    private let store = RoomProfileStore(directory: FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString))

    private func learned(_ name: String, cameraID: String = "webcam") throws -> RoomProfile {
        var rgba = [UInt8](repeating: 255, count: 64 * 36 * 4)
        for p in 0..<(64 * 36) {
            let color = UInt8(30 + ((p % 64 / 8 + 3 * (p / 64 / 8)) % 5) * 40)
            for channel in 0..<3 { rgba[p * 4 + channel] = color }
        }
        let frame = AccessorySamples(rgba: rgba, alpha: Array(repeating: 0, count: 64 * 36), width: 64, height: 36)
        let fingerprint = try #require(RoomFingerprint(frame))
        return RoomProfile(cameraID: cameraID, name: name, fingerprint: fingerprint)
    }

    @Test func oldAccessoryPositionsArePreservedButNeverAppliedAsAReference() throws {
        let id = UUID()
        let old: [String: Any] = [
            "id": id.uuidString, "cameraID": "webcam", "name": "Büro",
            "signature": ["width": 8, "height": 6, "parts": [
                ["indices": [0, 1, 2, 3], "reference": Data(repeating: 0, count: 16).base64EncodedString()]
            ]]
        ]
        let data = try JSONSerialization.data(withJSONObject: [
            "profiles": [old], "selectedIDs": ["webcam": id.uuidString], "automaticCameraIDs": ["webcam"]
        ])
        let rooms = try JSONDecoder().decode(RoomProfiles.self, from: data)
        let profile = try #require(rooms.selected(for: "webcam"))
        #expect(profile.needsReference && profile.reference == nil)
        #expect(!rooms.isAutomatic(for: "webcam"))
        #expect(try JSONDecoder().decode(RoomProfiles.self, from: JSONEncoder().encode(rooms)) == rooms)
    }

    @Test func aPersonOnlyProfileCanRecognizeItsRoomByFingerprint() throws {
        var rooms = RoomProfiles()
        try rooms.save(learned("Büro"))
        try rooms.setAutomatic(true, for: "webcam")
        let data = try JSONEncoder().encode(rooms)
        #expect(try JSONDecoder().decode(RoomProfiles.self, from: data) == rooms)
    }

    @Test func liveLearningIsScopedToAReferenceAndNeverMovesTheSelection() throws {
        defer { try? FileManager.default.removeItem(at: store.directory) }
        var rooms = RoomProfiles()
        let size = RoomAdaptation.width * RoomAdaptation.height
        var pixels = [UInt8](repeating: 255, count: size * 4)
        let first = try #require(RoomReference(width: 512, height: 288, rgba: pixels))
        let studio = RoomProfile(cameraID: "webcam", name: "Studio", reference: first)
        let other = try learned("Büro")
        try rooms.save(studio)
        try rooms.save(other)
        try rooms.setAutomatic(true, for: "webcam")
        #expect(studio.learningEnabled && !other.learningEnabled)
        #expect(throws: RoomProfileError.self) { try rooms.resetAdaptation(for: other.id, cameraID: "webcam") }
        #expect(throws: RoomProfileError.self) {
            try rooms.setLearningEnabled(false, for: studio.id, cameraID: "other")
        }
        try rooms.setLearningEnabled(false, for: studio.id, cameraID: "webcam")
        try rooms.resetAdaptation(for: studio.id, cameraID: "webcam")
        try store.save(rooms)
        rooms = try store.load()
        #expect(rooms.isAutomatic(for: "webcam") && rooms.selected(for: "webcam") == other)
        let reset = try #require(rooms.profiles.first { $0.id == studio.id })
        #expect(reset.learningKey != studio.learningKey && !reset.learningEnabled && reset.reference == first)
        try rooms.save(RoomProfile(id: studio.id, cameraID: "webcam", name: "Zuhause", reference: first))
        #expect(rooms.selected(for: "webcam")?.learningKey == reset.learningKey)
        pixels[0] = 38
        let next = try #require(RoomReference(width: 512, height: 288, rgba: pixels))
        try rooms.save(RoomProfile(id: studio.id, cameraID: "webcam", name: "Zuhause", reference: next))
        let replaced = try #require(rooms.selected(for: "webcam"))
        #expect(replaced.learningKey != reset.learningKey && !replaced.learningEnabled)
    }

    @Test func automaticChoicePersistsWithoutManualSelectionAndCanBeOverriddenPerCamera() throws {
        defer { try? FileManager.default.removeItem(at: store.directory) }
        var rooms = RoomProfiles()
        let front = try learned("Büro")
        try rooms.save(front)
        try rooms.select(nil, for: "webcam")
        try rooms.setAutomatic(true, for: "webcam")
        try rooms.save(learned("Mobil", cameraID: "laptop"))
        try rooms.setAutomatic(true, for: "laptop")
        try store.save(rooms)
        rooms = try store.load()
        #expect(rooms.selected(for: "webcam") == nil)
        #expect(rooms.isAutomatic(for: "webcam"))
        try rooms.select(front.id, for: "webcam")
        #expect(!rooms.isAutomatic(for: "webcam"))
        #expect(rooms.isAutomatic(for: "laptop"))
        try rooms.select(nil, for: "laptop")
        #expect(!rooms.isAutomatic(for: "laptop"))
        #expect(rooms.selected(for: "laptop") == nil)
    }

    @Test func savingAndRemovingKeepAutomaticModeOnlyWhileAReferenceRemains() throws {
        var rooms = RoomProfiles()
        var front = try learned("Büro")
        let side = try learned("Büro seitlich")
        try rooms.save(front)
        try rooms.save(RoomProfile(cameraID: "laptop", name: "Mobil"))
        #expect(throws: RoomProfileError.self) { try rooms.setAutomatic(true, for: "") }
        #expect(throws: RoomProfileError.self) { try rooms.setAutomatic(true, for: "laptop") }
        try rooms.setAutomatic(true, for: "webcam")
        try rooms.save(side)
        #expect(rooms.selected(for: "webcam") == side)
        #expect(rooms.isAutomatic(for: "webcam"))
        rooms.remove(side.id)
        #expect(rooms.isAutomatic(for: "webcam"))
        front.fingerprint = nil
        try rooms.save(front)
        #expect(!rooms.isAutomatic(for: "webcam"))
        try rooms.save(side)
        try rooms.setAutomatic(true, for: "webcam")
        rooms.remove(side.id)
        #expect(!rooms.isAutomatic(for: "webcam"))
    }

    @Test func viewsAndSelectionsSurviveRelaunchForEachCamera() throws {
        defer { try? FileManager.default.removeItem(at: store.directory) }
        var rooms = try store.load()
        #expect(rooms.profiles.isEmpty)
        let front = RoomProfile(cameraID: "webcam", name: "  Büro vorn\n")
        let side = RoomProfile(cameraID: "webcam", name: "Büro seitlich")
        let laptop = RoomProfile(cameraID: "laptop", name: "Büro vorn")
        try rooms.save(front)
        try rooms.save(side)
        try rooms.save(laptop)
        #expect(rooms.selected(for: "webcam") == side)
        try rooms.select(front.id, for: "webcam")
        try store.save(rooms)
        let restored = try store.load()
        #expect(restored == rooms)
        #expect(restored.selected(for: "webcam")?.name == "Büro vorn")
        #expect(restored.selected(for: "laptop") == laptop)
        #expect(restored.selected(for: "unknown") == nil)
        try rooms.select(nil, for: "webcam")
        try store.save(rooms)
        #expect(try store.load().selected(for: "webcam") == nil)
        #expect(try store.load().selected(for: "laptop") == laptop)
    }

    @Test func renamingAndRemovingNeverActivateAnotherView() throws {
        var rooms = RoomProfiles()
        var front = RoomProfile(cameraID: "webcam", name: "Büro")
        let side = RoomProfile(cameraID: "webcam", name: "Studio")
        try rooms.save(front)
        try rooms.save(side)
        front.name = "Büro vorn"
        try rooms.save(front)
        #expect(rooms.profiles == [front, side])
        #expect(rooms.selected(for: "webcam") == front)
        rooms.remove(side.id)
        #expect(rooms.selected(for: "webcam") == front)
        try rooms.save(side)
        rooms.remove(side.id)
        #expect(rooms.selected(for: "webcam") == nil)
        #expect(rooms.profiles == [front])
    }

    @Test func invalidEditsAndCrossCameraSelectionsPreserveState() throws {
        var rooms = RoomProfiles()
        let front = RoomProfile(cameraID: "webcam", name: "Büro")
        try rooms.save(front)
        let original = rooms
        let invalid = [
            RoomProfile(cameraID: "webcam", name: " büRO "),
            RoomProfile(cameraID: "webcam", name: " \n"),
            RoomProfile(cameraID: "", name: "Zuhause"),
            RoomProfile(id: front.id, cameraID: "laptop", name: "Büro")
        ]
        for profile in invalid {
            #expect(throws: RoomProfileError.self) { try rooms.save(profile) }
        }
        #expect(throws: RoomProfileError.self) { try rooms.select(front.id, for: "laptop") }
        #expect(throws: RoomProfileError.self) { try rooms.select(UUID(), for: "webcam") }
        #expect(rooms == original)
    }

    @Test func rejectsCorruptFilesAndCrossCameraSelectionsOnLoad() throws {
        defer { try? FileManager.default.removeItem(at: store.directory) }
        var rooms = RoomProfiles()
        let front = RoomProfile(cameraID: "webcam", name: "Büro")
        try rooms.save(front)
        try store.save(rooms)
        let path = store.directory.appendingPathComponent("profiles.json")
        let profile = try JSONSerialization.jsonObject(with: JSONEncoder().encode(front))
        let duplicates = try JSONSerialization.data(withJSONObject: ["profiles": [profile, profile], "selectedIDs": [:]])
        let mismatch = try JSONSerialization.data(withJSONObject: [
            "profiles": [profile], "selectedIDs": ["laptop": front.id.uuidString]
        ])
        let noReference = try JSONSerialization.data(withJSONObject: [
            "profiles": [profile], "selectedIDs": [:], "automaticCameraIDs": ["webcam"]
        ])
        let encoded = try JSONEncoder().encode(learned("Büro"))
        var corrupt = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        corrupt["signature"] = ["width": 0, "height": 0, "parts": []]
        let invalidSignature = try JSONSerialization.data(withJSONObject: ["profiles": [corrupt], "selectedIDs": [:]])
        for invalid in [Data("Bad JSON".utf8), duplicates, mismatch, noReference, invalidSignature] {
            try invalid.write(to: path)
            #expect(throws: RoomProfileError.self) { try store.load() }
            #expect(try Data(contentsOf: path) == invalid)
        }
    }
}
