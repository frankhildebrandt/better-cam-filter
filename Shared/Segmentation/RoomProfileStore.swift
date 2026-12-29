import Foundation

struct RoomProfileStore: Sendable {
    let directory: URL

    static var applicationStore: Self {
        Self(directory: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("BetterCam/Rooms", isDirectory: true))
    }

    private var manifest: URL { directory.appendingPathComponent("profiles.json") }

    func load() throws -> RoomProfiles {
        guard FileManager.default.fileExists(atPath: manifest.path) else { return RoomProfiles() }
        let data = try Data(contentsOf: manifest)
        do { return try JSONDecoder().decode(RoomProfiles.self, from: data) }
        catch { throw RoomProfileError.invalidData }
    }

    func save(_ rooms: RoomProfiles) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(rooms).write(to: manifest, options: .atomic)
    }
}
