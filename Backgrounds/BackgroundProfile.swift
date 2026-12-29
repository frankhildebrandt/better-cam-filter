import Foundation

struct BackgroundAsset: Codable, Identifiable, Equatable, Sendable {
    var id: UUID
    var name: String
    var filename: String
}

struct BackgroundProfile: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var name = ""
    var prePrompt = ""
    var assets: [BackgroundAsset] = []

    var isValid: Bool { !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    func prompt(context: String) -> String {
        var sections = ["""
            Erzeuge mit dem Bildgenerierungswerkzeug genau ein fertiges Hintergrundbild für eine Webcam im Querformat 16:9.
            Wähle eine Perspektive auf Augenhöhe mit natürlicher Tiefenwirkung. Keine Personen, keine Kamera und keine Geräte im Vordergrund.
            """]
        if isValid { sections.append("Profil „\(name)“") }
        let instructions = prePrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if !instructions.isEmpty { sections.append("Feste Vorgaben für dieses Profil\n\(instructions)") }
        if !assets.isEmpty {
            sections.append("Verwende jedes angehängte Referenzbild als visuelle Vorgabe, auch wenn es im Zusatzkontext nicht erwähnt wird.")
        }
        let extra = context.trimmingCharacters(in: .whitespacesAndNewlines)
        if !extra.isEmpty { sections.append("Zusätzlicher Kontext für dieses Bild\n\(extra)") }
        sections.append("Speichere das fertige Bild als background.png im aktuellen Arbeitsverzeichnis.")
        return sections.joined(separator: "\n\n")
    }
}

struct BackgroundAssetImport: Identifiable, Sendable {
    let id = UUID()
    var name: String
    var data: Data
    /// The image MIME type is determined when importing, rather than trusting its filename.
    var fileExtension: String
}

/// Leave room for JSON and prompt text after 45 MiB of references expand to 60 MiB of Base64.
struct BackgroundReferences: Sendable {
    static let maximumBytes = 45 * 1024 * 1024
    private(set) var files: [(url: URL, size: Int)] = []
    private(set) var byteCount = 0

    mutating func include(size: Int, url: URL? = nil) throws {
        guard size > 0 else { throw BackgroundError.message("Ein Referenzbild ist leer.") }
        guard size <= Self.maximumBytes - byteCount else {
            throw BackgroundError.message("Die Referenzbilder dürfen zusammen höchstens 45 MiB groß sein. Bitte verkleinere oder entferne Bilder im Profil.")
        }
        byteCount += size
        if let url { files.append((url, size)) }
    }
}

struct BackgroundProfileStore: Sendable {
    let directory: URL

    static var applicationStore: Self {
        Self(directory: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("BetterCam/Backgrounds", isDirectory: true))
    }

    private var manifest: URL { directory.appendingPathComponent("profiles.json") }
    private var assetDirectory: URL { directory.appendingPathComponent("Assets", isDirectory: true) }

    func load() throws -> [BackgroundProfile] {
        guard FileManager.default.fileExists(atPath: manifest.path) else { return [] }
        return try JSONDecoder().decode([BackgroundProfile].self, from: Data(contentsOf: manifest))
    }

    func assetURL(_ asset: BackgroundAsset) throws -> URL {
        let filename = asset.filename
        guard !filename.isEmpty, filename != ".", filename != "..",
              !filename.contains("/"), !filename.utf8.contains(0) else {
            throw BackgroundError.message("Ungültiger Asset-Dateiname im Profil.")
        }
        let url = assetDirectory.appendingPathComponent(filename, isDirectory: false)
        // A reference must be the local copy the user imported, even if a manifest is edited.
        guard !isLink(assetDirectory), !isLink(url) else {
            throw BackgroundError.message("Verknüpfte Referenzbilder werden nicht unterstützt. Bitte „\(asset.name)“ erneut importieren.")
        }
        return url
    }

    func references(_ assets: [BackgroundAsset], pending: [BackgroundAssetImport] = []) throws -> BackgroundReferences {
        var references = BackgroundReferences()
        for asset in assets {
            try Task.checkCancellation()
            let url = try assetURL(asset)
            guard let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
                  values.isRegularFile == true, let size = values.fileSize, size > 0 else {
                throw BackgroundError.message("„\(asset.name)“ ist kein lesbares Referenzbild. Bitte erneut importieren.")
            }
            try references.include(size: size, url: url)
        }
        for item in pending { try references.include(size: item.data.count) }
        return references
    }

    private func isLink(_ url: URL) -> Bool {
        (try? FileManager.default.destinationOfSymbolicLink(atPath: url.path)) != nil
    }

    func save(_ profile: BackgroundProfile, importing imports: [BackgroundAssetImport]) throws -> [BackgroundProfile] {
        guard profile.isValid else { throw BackgroundError.message("Bitte einen Profilnamen eingeben.") }
        var profiles = try load()
        var updated = profile
        updated.name = updated.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let previous = profiles.first { $0.id == updated.id }?.assets ?? []
        _ = try references(updated.assets, pending: imports)
        try FileManager.default.createDirectory(at: assetDirectory, withIntermediateDirectories: true)
        var written: [URL] = []
        do {
            for item in imports {
                let id = UUID()
                let asset = BackgroundAsset(id: id, name: item.name, filename: "\(id.uuidString).\(item.fileExtension)")
                let url = try assetURL(asset)
                try item.data.write(to: url, options: .atomic)
                written.append(url)
                updated.assets.append(asset)
            }
            if let index = profiles.firstIndex(where: { $0.id == updated.id }) { profiles[index] = updated }
            else { profiles.append(updated) }
            try write(profiles)
        } catch {
            for url in written { try? FileManager.default.removeItem(at: url) }
            throw error
        }
        removeUnusedAssets(previous, retainedBy: profiles)
        return profiles
    }

    func delete(_ id: UUID) throws -> [BackgroundProfile] {
        var profiles = try load()
        guard let index = profiles.firstIndex(where: { $0.id == id }) else { return profiles }
        let previous = profiles.remove(at: index).assets
        try write(profiles)
        removeUnusedAssets(previous, retainedBy: profiles)
        return profiles
    }

    func generationDirectory() throws -> URL {
        let url = directory.appendingPathComponent("Generations/\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func write(_ profiles: [BackgroundProfile]) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(profiles).write(to: manifest, options: .atomic)
    }

    /// Only remove copies that this edit actually detached. Never sweep the entire directory.
    private func removeUnusedAssets(_ previous: [BackgroundAsset], retainedBy profiles: [BackgroundProfile]) {
        let retained = Set(profiles.flatMap(\.assets).map(\.filename))
        for asset in previous where !retained.contains(asset.filename) {
            guard let url = try? assetURL(asset),
                  (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
            try? FileManager.default.removeItem(at: url)
        }
    }
}

enum BackgroundError: LocalizedError {
    case message(String)
    var errorDescription: String? {
        switch self { case .message(let message): message }
    }
}
