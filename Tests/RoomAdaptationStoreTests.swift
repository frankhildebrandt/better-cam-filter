import Foundation
import Testing
@testable import BetterCamCore

struct RoomAdaptationStoreTests {
    private let store = RoomProfileStore(directory: FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString))
    private var path: URL { store.directory.appendingPathComponent("adaptation.json") }

    @Test func checkpointsReplaceThePreviousSetWithoutRewritingProfiles() throws {
        defer { try? FileManager.default.removeItem(at: store.directory) }
        #expect(try store.loadAdaptations().isEmpty)
        var rooms = RoomProfiles()
        try rooms.save(RoomProfile(cameraID: "camera", name: "Studio"))
        try store.save(rooms)
        let manifest = store.directory.appendingPathComponent("profiles.json")
        let original = try Data(contentsOf: manifest)

        let a = UUID(), b = UUID()
        var learned = RoomAdaptation()
        learned.approach(-2, at: 0)
        learned.approach(2, at: RoomAdaptation.count - 1)
        let values = [a: learned, b: RoomAdaptation()]
        try store.saveAdaptations(values)
        #expect(try store.loadAdaptations() == values)
        let remaining = [b: RoomAdaptation()]
        try store.saveAdaptations(remaining)
        #expect(try store.loadAdaptations() == remaining)
        try store.saveAdaptations([:])
        #expect(try store.loadAdaptations().isEmpty)
        #expect(try Data(contentsOf: manifest) == original)
    }

    @Test func invalidKeysAndDamagedEntriesAreSkippedIndividually() throws {
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let id = UUID()
        let valid = [id: RoomAdaptation()]
        try store.saveAdaptations(valid)
        let data = try Data(contentsOf: path)
        var entries = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        entries["not-a-uuid"] = entries[id.uuidString]
        entries[UUID().uuidString] = NSNull()
        entries[UUID().uuidString] = Data(repeating: 0, count: RoomAdaptation.count - 1).base64EncodedString()
        for byte in [UInt8(RoomAdaptation.limit + 1), 128] {
            entries[UUID().uuidString] = Data(repeating: byte, count: RoomAdaptation.count).base64EncodedString()
        }
        try JSONSerialization.data(withJSONObject: entries).write(to: path)
        #expect(try store.loadAdaptations() == valid)
    }

    @Test func aCorruptCheckpointDoesNotPreventLoadingRoomProfiles() throws {
        defer { try? FileManager.default.removeItem(at: store.directory) }
        var rooms = RoomProfiles()
        try rooms.save(RoomProfile(cameraID: "camera", name: "Studio"))
        try store.save(rooms)
        let corrupt = Data("invalid".utf8)
        try corrupt.write(to: path)
        #expect(throws: DecodingError.self) { try store.loadAdaptations() }
        #expect(try store.load() == rooms)
        #expect(try Data(contentsOf: path) == corrupt)
    }
}
