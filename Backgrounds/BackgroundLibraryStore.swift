import Darwin
import Foundation

struct BackgroundLibraryStore: Sendable {
    let directory: URL

    private var libraryDirectory: URL { directory.appendingPathComponent("Library", isDirectory: true) }
    private var manifest: URL { libraryDirectory.appendingPathComponent("library.json") }

    /// Load newest entries first, importing the previous single background on first use.
    func load() throws -> BackgroundLibrary {
        try checkLocation()
        if FileManager.default.fileExists(atPath: manifest.path) { return try readManifest() }
        let legacy = directory.appendingPathComponent("last-background.png")
        guard FileManager.default.fileExists(atPath: legacy.path) else { return BackgroundLibrary() }
        guard !isLink(legacy), try legacy.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
            throw BackgroundError.message("Der bisherige Hintergrund ist keine reguläre Bilddatei.")
        }
        let entry = GeneratedBackground(name: "Bisheriger Hintergrund")
        return try insert(Data(contentsOf: legacy), entry: entry, into: BackgroundLibrary())
    }

    func imageURL(_ entry: GeneratedBackground) -> URL {
        libraryDirectory.appendingPathComponent("\(entry.id.uuidString).png")
    }

    func validatedImageURL(_ entry: GeneratedBackground) throws -> URL {
        try checkLocation()
        let url = imageURL(entry)
        guard !isLink(url), (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else {
            throw BackgroundError.message("„\(entry.name)“ ist keine verfügbare Bilddatei. Bitte erneut importieren.")
        }
        return url
    }

    /// Read sizes only for the images listed in the library. Unknown files are never part of a cleanup.
    func fileSizes(for entries: [GeneratedBackground]) throws -> [UUID: Int64] {
        try checkLocation()
        var sizes: [UUID: Int64] = [:]
        for entry in entries {
            try Task.checkCancellation()
            let url = imageURL(entry)
            guard !isLink(url), let info = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  info.isRegularFile == true, let size = info.fileSize else { continue }
            sizes[entry.id] = Int64(size)
        }
        return sizes
    }

    /// Preserve the stored PNG byte for byte. Never offer an unrelated file renamed to .png.
    func exportPNG(_ entry: GeneratedBackground) throws -> Data {
        guard try readManifest().images.contains(where: { $0.id == entry.id }) else { throw missingEntry }
        let data = try Data(contentsOf: validatedImageURL(entry), options: .mappedIfSafe)
        guard BackgroundImages.isReadablePNG(data) else {
            throw BackgroundError.message("„\(entry.name)“ ist kein lesbares PNG-Bild.")
        }
        return data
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

    /// Only purge trashed copies. Commit the manifest first and never recursively delete a path.
    func purge(_ ids: Set<UUID>) throws -> BackgroundLibrary {
        let original = try readManifest()
        let discarded = original.images.filter { $0.isTrashed && ids.contains($0.id) }
        guard !discarded.isEmpty else { return original }
        for entry in discarded {
            let url = imageURL(entry)
            if FileManager.default.fileExists(atPath: url.path) || isLink(url) {
                _ = try validatedImageURL(entry)
            }
        }
        var library = original
        library.images.removeAll { $0.isTrashed && ids.contains($0.id) }
        try write(library)
        var removed = Set<UUID>()
        for entry in discarded {
            if unlink(imageURL(entry).path) != 0, errno != ENOENT {
                let failure = POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
                library.images = original.images.filter { !removed.contains($0.id) }
                try write(library)
                throw failure
            }
            removed.insert(entry.id)
        }
        return library
    }

    private var missingEntry: BackgroundError {
        .message("Dieses Bild ist nicht mehr in der Mediathek.")
    }

    private func isLink(_ url: URL) -> Bool {
        (try? FileManager.default.destinationOfSymbolicLink(atPath: url.path)) != nil
    }

    private func checkLocation() throws {
        guard !isLink(directory), !isLink(libraryDirectory), !isLink(manifest) else {
            throw BackgroundError.message("Die Mediathek enthält eine unzulässige Verknüpfung.")
        }
    }

    private func readManifest() throws -> BackgroundLibrary {
        try checkLocation()
        guard try manifest.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
            throw BackgroundError.message("Die Bildliste der Mediathek ist keine reguläre Datei.")
        }
        let data = try Data(contentsOf: manifest)
        let decoder = JSONDecoder()
        let library: BackgroundLibrary
        if let images = try? decoder.decode([GeneratedBackground].self, from: data) {
            library = BackgroundLibrary(images: images)
        } else {
            library = try decoder.decode(BackgroundLibrary.self, from: data)
        }
        try validate(library)
        return library
    }

    private func validate(_ library: BackgroundLibrary) throws {
        guard Set(library.images.map(\.id)).count == library.images.count,
              Set(library.folders.map(\.id)).count == library.folders.count else {
            throw BackgroundError.message("Die Mediathek enthält doppelte Bild- oder Ordnerkennungen.")
        }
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
            _ = unlink(destination.path)
            throw error
        }
        return updated
    }

    private func write(_ library: BackgroundLibrary) throws {
        try checkLocation()
        try validate(library)
        try FileManager.default.createDirectory(at: libraryDirectory, withIntermediateDirectories: true)
        try JSONEncoder().encode(library).write(to: manifest, options: .atomic)
    }
}
