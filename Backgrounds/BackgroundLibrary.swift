import Foundation

struct BackgroundFolder: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var name: String
}

struct GeneratedBackground: Codable, Identifiable, Equatable, Sendable {
    let id: UUID
    let createdAt: Date
    var name: String
    var folderID: UUID?
    var tags = [String]()
    var isFavorite = false
    var isTrashed = false
    let isGenerated: Bool?

    init(name: String, folderID: UUID? = nil, isGenerated: Bool? = nil) {
        id = UUID()
        createdAt = Date()
        self.name = name
        self.folderID = folderID
        self.isGenerated = isGenerated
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

    /// Before folders were introduced only the ID, name and creation time were recorded.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        createdAt = try values.decode(Date.self, forKey: .createdAt)
        name = try values.decode(String.self, forKey: .name)
        folderID = try values.decodeIfPresent(UUID.self, forKey: .folderID)
        tags = try values.decodeIfPresent([String].self, forKey: .tags) ?? []
        isFavorite = try values.decodeIfPresent(Bool.self, forKey: .isFavorite) ?? false
        isTrashed = try values.decodeIfPresent(Bool.self, forKey: .isTrashed) ?? false
        isGenerated = try values.decodeIfPresent(Bool.self, forKey: .isGenerated)
    }
}

struct BackgroundLibrary: Codable, Equatable, Sendable {
    var images: [GeneratedBackground] = []
    private(set) var folders: [BackgroundFolder] = []

    /// Keep up to four favorites within reach, leaving the other slots for recent images.
    var quickAccess: [GeneratedBackground] {
        let visible = images.lazy.filter { !$0.isTrashed }
        let favorites = Array(visible.filter(\.isFavorite).prefix(4))
        let pinned = Set(favorites.map(\.id))
        return favorites + visible.filter { !pinned.contains($0.id) }.prefix(8 - favorites.count)
    }

    var tags: [String] {
        Self.uniqueTags(images.lazy.filter { !$0.isTrashed }.flatMap(\.tags))
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    mutating func saveFolder(_ folder: BackgroundFolder) throws {
        var folder = folder
        folder.name = folder.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !folder.name.isEmpty else { throw BackgroundError.message("Bitte einen Ordnernamen eingeben.") }
        guard !folders.contains(where: { $0.id != folder.id && $0.name.caseInsensitiveCompare(folder.name) == .orderedSame })
        else { throw BackgroundError.message("Diesen Ordner gibt es bereits.") }
        folders.removeAll { $0.id == folder.id }
        folders.append(folder)
        folders.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    mutating func removeFolder(_ id: UUID) {
        folders.removeAll { $0.id == id }
        for index in images.indices where images[index].folderID == id { images[index].folderID = nil }
    }

    mutating func edit(_ ids: Set<UUID>, _ change: (inout GeneratedBackground) -> Void) throws {
        let indices = images.indices.filter { ids.contains(images[$0].id) }
        guard indices.count == ids.count else {
            throw BackgroundError.message("Ein ausgewähltes Bild ist nicht mehr in der Mediathek.")
        }
        for index in indices {
            var image = images[index]
            change(&image)
            image.name = image.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !image.name.isEmpty else { throw BackgroundError.message("Bitte einen Bildnamen eingeben.") }
            if let id = image.folderID, !folders.contains(where: { $0.id == id }) {
                throw BackgroundError.message("Der Ordner ist nicht mehr vorhanden.")
            }
            image.tags = Self.uniqueTags(image.tags)
            images[index] = image
        }
    }

    private static func uniqueTags(_ tags: some Sequence<String>) -> [String] {
        var seen = Set<String>()
        return tags.compactMap { tag in
            let name = tag.trimmingCharacters(in: .whitespacesAndNewlines)
            return !name.isEmpty && seen.insert(name.lowercased()).inserted ? name : nil
        }
    }
}
