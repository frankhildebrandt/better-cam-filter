import Foundation

extension BackgroundFilter.Scope {
    static let collections: [Self] = [.all, .favorites, .generated, .unfiled]

    func title(in library: BackgroundLibrary) -> String {
        switch self {
        case .all: "Alle Bilder"
        case .favorites: "Favoriten"
        case .generated: "Generiert"
        case .unfiled: "Ohne Ordner"
        case .trash: "Papierkorb"
        case .folder(let id): library.folders.first { $0.id == id }?.name ?? "Ordner"
        case .tag(let tag): tag
        }
    }

    var icon: String {
        switch self {
        case .all: "photo.on.rectangle"
        case .favorites: "star"
        case .generated: "sparkles"
        case .unfiled: "tray"
        case .trash: "trash"
        case .folder: "folder"
        case .tag: "tag"
        }
    }
}
