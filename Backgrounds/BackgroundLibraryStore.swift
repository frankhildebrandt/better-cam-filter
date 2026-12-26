import Darwin
import Foundation

struct GeneratedBackground: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var name: String
    var createdAt = Date()
    var isFavorite = false

    func matches(_ search: String, favoritesOnly: Bool) -> Bool {
        guard !favoritesOnly || isFavorite else { return false }
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return query.isEmpty || name.localizedStandardContains(query)
    }

    /// The save dialog supplies the PNG extension. A profile name may contain path separators.
    var exportName: String {
        let separators = CharacterSet.controlCharacters.union(CharacterSet(charactersIn: "/:"))
        let clean = name.components(separatedBy: separators).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let stem = clean.lowercased().hasSuffix(".png") ? String(clean.dropLast(4)) : clean
        let title = stem.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
        var result = ""
        for character in title {
            guard result.utf8.count + character.utf8.count <= 240 else { break }
            result.append(character)
        }
        return result.isEmpty ? "Hintergrund" : result
    }
}

extension GeneratedBackground {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        createdAt = try values.decode(Date.self, forKey: .createdAt)
        isFavorite = try values.decodeIfPresent(Bool.self, forKey: .isFavorite) ?? false
    }
}

struct BackgroundLibraryStore: Sendable {
    let directory: URL

    private var libraryDirectory: URL { directory.appendingPathComponent("Library", isDirectory: true) }
    private var manifest: URL { libraryDirectory.appendingPathComponent("library.json") }

    /// Load newest entries first, importing the previous single background on first use.
    func load() throws -> [GeneratedBackground] {
        try checkLocation()
        if FileManager.default.fileExists(atPath: manifest.path) { return try readManifest() }
        let legacy = directory.appendingPathComponent("last-background.png")
        guard FileManager.default.fileExists(atPath: legacy.path) else { return [] }
        guard !isLink(legacy), try legacy.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
            throw BackgroundError.message("Der bisherige Hintergrund ist keine reguläre Bilddatei.")
        }
        let entry = GeneratedBackground(name: "Bisheriger Hintergrund")
        try write(Data(contentsOf: legacy), entry: entry, entries: [entry])
        return [entry]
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
        guard try readManifest().contains(where: { $0.id == entry.id }) else { throw missingEntry }
        let data = try Data(contentsOf: validatedImageURL(entry), options: .mappedIfSafe)
        guard BackgroundImages.isReadablePNG(data) else {
            throw BackgroundError.message("„\(entry.name)“ ist kein lesbares PNG-Bild.")
        }
        return data
    }

    func save(_ png: Data, name: String) throws -> [GeneratedBackground] {
        let entries = try load()
        let entry = GeneratedBackground(name: name)
        let updated = [entry] + entries
        try write(png, entry: entry, entries: updated)
        return updated
    }

    func setFavorite(_ favorite: Bool, for id: UUID) throws -> [GeneratedBackground] {
        var entries = try readManifest()
        guard let index = entries.firstIndex(where: { $0.id == id }) else { throw missingEntry }
        entries[index].isFavorite = favorite
        try writeManifest(entries)
        return entries
    }

    /// Commit the index first so a failed manifest write cannot lose an image.
    /// unlink is deliberately non-recursive and never follows a replaced link.
    func delete(_ id: UUID) throws -> [GeneratedBackground] {
        let entries = try readManifest()
        guard let entry = entries.first(where: { $0.id == id }) else { throw missingEntry }
        let url = imageURL(entry)
        let exists = FileManager.default.fileExists(atPath: url.path)
        if exists || isLink(url) { _ = try validatedImageURL(entry) }
        let remaining = entries.filter { $0.id != id }
        try writeManifest(remaining)
        if exists, unlink(url.path) != 0, errno != ENOENT {
            let failure = POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            try writeManifest(entries)
            throw failure
        }
        return remaining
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

    private func readManifest() throws -> [GeneratedBackground] {
        try checkLocation()
        guard try manifest.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
            throw BackgroundError.message("Die Bildliste der Mediathek ist keine reguläre Datei.")
        }
        let entries = try JSONDecoder().decode([GeneratedBackground].self, from: Data(contentsOf: manifest))
        guard Set(entries.map(\.id)).count == entries.count else {
            throw BackgroundError.message("Die Mediathek enthält doppelte Bildkennungen.")
        }
        return entries
    }

    private func writeManifest(_ entries: [GeneratedBackground]) throws {
        try JSONEncoder().encode(entries).write(to: manifest, options: .atomic)
    }

    /// Commit metadata only after the image is safely stored; roll back on failure.
    private func write(_ png: Data, entry: GeneratedBackground, entries: [GeneratedBackground]) throws {
        try FileManager.default.createDirectory(at: libraryDirectory, withIntermediateDirectories: true)
        let destination = imageURL(entry)
        try png.write(to: destination, options: .atomic)
        do {
            try writeManifest(entries)
        } catch {
            _ = unlink(destination.path)
            throw error
        }
    }
}
