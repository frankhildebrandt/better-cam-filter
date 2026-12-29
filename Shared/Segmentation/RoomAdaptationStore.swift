import Foundation

extension RoomProfileStore {
    private var adaptationFile: URL { directory.appendingPathComponent("adaptation.json") }

    /// A damaged entry must not discard the learned values of other room views.
    func loadAdaptations() throws -> [UUID: RoomAdaptation] {
        guard FileManager.default.fileExists(atPath: adaptationFile.path) else { return [:] }
        let data = try Data(contentsOf: adaptationFile)
        let entries = try JSONDecoder().decode([String: AdaptationEntry].self, from: data)
        var values = [UUID: RoomAdaptation]()
        for (key, entry) in entries {
            if let id = UUID(uuidString: key), let value = entry.value { values[id] = value }
        }
        return values
    }

    /// Checkpoint only the small adjustments, leaving the original room photos untouched.
    func saveAdaptations(_ values: [UUID: RoomAdaptation]) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        let entries = Dictionary(uniqueKeysWithValues: values.map { ($0.key.uuidString, $0.value) })
        try JSONEncoder().encode(entries).write(to: adaptationFile, options: .atomic)
    }

    private struct AdaptationEntry: Decodable {
        let value: RoomAdaptation?

        init(from decoder: any Decoder) {
            value = try? RoomAdaptation(from: decoder)
        }
    }
}
