import Foundation

struct BackgroundFilter {
    enum Scope: Hashable, Codable {
        case all, favorites, generated, unfiled, trash
        case folder(UUID), tag(String)

        var folderID: UUID? {
            if case .folder(let id) = self { return id }
            return nil
        }

        /// Keep a renamed folder by ID and follow a tag's spelling across library edits.
        func quickSelection(in library: BackgroundLibrary) -> Self? {
            switch self {
            case .trash: return nil
            case .folder(let id): return library.folders.contains { $0.id == id } ? self : nil
            case .tag(let tag):
                return library.tags.first { $0.caseInsensitiveCompare(tag) == .orderedSame }.map(Self.tag)
            default: return self
            }
        }

        func includes(_ image: GeneratedBackground) -> Bool {
            guard !image.isTrashed else { return self == .trash }
            switch self {
            case .all: return true
            case .favorites: return image.isFavorite
            case .generated: return image.isGenerated == true
            case .unfiled: return image.folderID == nil
            case .trash: return false
            case .folder(let id): return image.folderID == id
            case .tag(let tag): return image.tags.contains { $0.caseInsensitiveCompare(tag) == .orderedSame }
            }
        }
    }

    enum Order: String, CaseIterable {
        case newest = "Neueste zuerst"
        case oldest = "Älteste zuerst"
        case name = "Name"
    }

    var scope = Scope.all
    var query = ""
    var order = Order.newest

    /// Match every word against the title, folder or tags. The manifest is already newest first.
    func results(in library: BackgroundLibrary) -> [GeneratedBackground] {
        let terms = query.split(whereSeparator: \.isWhitespace)
        var matches = library.images.filter { image in
            guard scope.includes(image) else { return false }
            guard !terms.isEmpty else { return true }
            let folder = library.folders.first { $0.id == image.folderID }
            let text = ([image.name, folder?.name ?? ""] + image.tags).joined(separator: " ")
            return terms.allSatisfy { text.localizedStandardContains($0) }
        }
        switch order {
        case .newest: break
        case .oldest: matches.reverse()
        case .name: matches.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }
        return matches
    }
}
