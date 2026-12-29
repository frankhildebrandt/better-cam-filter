import Foundation

struct BackgroundLibraryStore: Sendable {
    let directory: URL

    private var libraryDirectory: URL { directory.appendingPathComponent("Library", isDirectory: true) }
    private var manifest: URL { libraryDirectory.appendingPathComponent("library.json") }

    /// Accept both the original array and the folder-aware manifest. Never replace unreadable data.
    func load() throws -> BackgroundLibrary {
        if FileManager.default.fileExists(atPath: manifest.path) {
            let data = try Data(contentsOf: manifest)
            let decoder = JSONDecoder()
            if let images = try? decoder.decode([GeneratedBackground].self, from: data) {
                return BackgroundLibrary(images: images)
            }
            return try decoder.decode(BackgroundLibrary.self, from: data)
        }
        let legacy = directory.appendingPathComponent("last-background.png")
        guard FileManager.default.fileExists(atPath: legacy.path) else { return BackgroundLibrary() }
        let entry = GeneratedBackground(name: "Bisheriger Hintergrund")
        return try insert(Data(contentsOf: legacy), entry: entry, into: BackgroundLibrary())
    }

    func imageURL(_ entry: GeneratedBackground) -> URL {
        libraryDirectory.appendingPathComponent("\(entry.id.uuidString).png")
    }

    func save(_ png: Data, name: String, folderID: UUID? = nil, isGenerated: Bool = false) throws -> BackgroundLibrary {
        let library = try load()
        let target = library.folders.first { $0.id == folderID }
        let entry = GeneratedBackground(name: name, folderID: target?.id, isGenerated: isGenerated)
        return try insert(png, entry: entry, into: library)
    }

    func update(_ change: (inout BackgroundLibrary) throws -> Void) throws -> BackgroundLibrary {
        var library = try load()
        try change(&library)
        try write(library)
        return library
    }

    /// Remove only trashed copies. Keep failed deletions in the trash so they can be retried.
    func purge(_ ids: Set<UUID>) throws -> BackgroundLibrary {
        let original = try load()
        var library = original
        let discarded = original.images.filter { $0.isTrashed && ids.contains($0.id) }
        library.images.removeAll { $0.isTrashed && ids.contains($0.id) }
        try write(library)
        var removed = Set<UUID>()
        do {
            for entry in discarded {
                let url = imageURL(entry)
                if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
                removed.insert(entry.id)
            }
        } catch {
            library.images = original.images.filter { !removed.contains($0.id) }
            try write(library)
            throw error
        }
        return library
    }

    /// Commit metadata only after the image is safely stored. Roll back on failure.
    private func insert(_ png: Data, entry: GeneratedBackground, into library: BackgroundLibrary) throws -> BackgroundLibrary {
        var updated = library
        updated.images.insert(entry, at: 0)
        try FileManager.default.createDirectory(at: libraryDirectory, withIntermediateDirectories: true)
        let destination = imageURL(entry)
        try png.write(to: destination, options: .atomic)
        do {
            try write(updated)
        } catch {
            try? FileManager.default.removeItem(at: destination)
            throw error
        }
        return updated
    }

    private func write(_ library: BackgroundLibrary) throws {
        try FileManager.default.createDirectory(at: libraryDirectory, withIntermediateDirectories: true)
        try JSONEncoder().encode(library).write(to: manifest, options: .atomic)
    }
}
