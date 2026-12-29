import AppKit
import Combine
import ImageIO
import UniformTypeIdentifiers

@MainActor
final class BackgroundModel: ObservableObject {
    @Published private(set) var profiles: [BackgroundProfile] = []
    @Published var selectedProfileID: UUID? {
        didSet { defaults.set(selectedProfileID?.uuidString, forKey: "backgroundProfileID") }
    }
    @Published var context = ""
    @Published var automaticallyStartServer = UserDefaults.standard.object(forKey: "codexAutomaticallyStartServer") as? Bool ?? true {
        didSet { UserDefaults.standard.set(automaticallyStartServer, forKey: "codexAutomaticallyStartServer") }
    }
    @Published var serverAddress = UserDefaults.standard.string(forKey: "codexServerAddress") ?? "ws://127.0.0.1:4500" {
        didSet { UserDefaults.standard.set(serverAddress, forKey: "codexServerAddress") }
    }
    @Published private(set) var isGenerating = false
    @Published private(set) var status = ""
    @Published private(set) var error: String?
    @Published private(set) var generatedImage: NSImage?
    @Published private(set) var library: [GeneratedBackground] = []
    @Published private(set) var libraryError: String?
    private let store: BackgroundProfileStore
    private let libraryStore: BackgroundLibraryStore
    private let defaults: UserDefaults
    private static let lastBackgroundKey = "lastBackgroundLibraryID"
    private let client = CodexBackgroundClient()
    private var generation: Task<Void, Never>?

    var selectedProfile: BackgroundProfile? { profiles.first { $0.id == selectedProfileID } }

    init(store: BackgroundProfileStore = .applicationStore, defaults: UserDefaults = .standard) {
        self.store = store
        self.libraryStore = BackgroundLibraryStore(directory: store.directory)
        self.defaults = defaults
        do {
            profiles = try store.load()
            let saved = defaults.string(forKey: "backgroundProfileID").flatMap(UUID.init(uuidString:))
            selectedProfileID = profiles.first(where: { $0.id == saved })?.id ?? profiles.first?.id
        } catch { self.error = "Profile konnten nicht geladen werden: \(error.localizedDescription)" }
        do { library = try libraryStore.load() }
        catch { libraryError = "Mediathek konnte nicht geladen werden: \(error.localizedDescription)" }
    }

    func imageURL(_ entry: GeneratedBackground) -> URL { libraryStore.imageURL(entry) }

    func restoreLastBackground(camera: CameraModel) {
        let entry: GeneratedBackground?
        if let saved = defaults.string(forKey: Self.lastBackgroundKey) {
            entry = library.first { $0.id.uuidString == saved }
            if entry == nil, libraryError == nil {
                libraryError = "Der zuletzt gewählte Hintergrund fehlt in der Mediathek."
            }
        } else {
            // Older versions kept the images, but did not record which one was selected.
            entry = library.first
        }
        if let entry { select(entry, camera: camera) }
    }

    func importBackground(_ url: URL, camera: CameraModel) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            guard let image = NSImage(contentsOf: url),
                  let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
                  let png = NSBitmapImageRep(cgImage: cgImage).representation(using: .png, properties: [:]) else {
                throw BackgroundError.message("Das Hintergrundbild konnte nicht geöffnet werden.")
            }
            try saveAndActivate(png, image: cgImage, name: url.deletingPathExtension().lastPathComponent, camera: camera)
        } catch { libraryError = error.localizedDescription }
    }

    func select(_ entry: GeneratedBackground, camera: CameraModel) {
        guard let image = NSImage(contentsOf: imageURL(entry)),
              let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            libraryError = "„\(entry.name)“ konnte nicht geöffnet werden."
            return
        }
        activate(cgImage, entry: entry, camera: camera)
    }

    private func saveAndActivate(_ png: Data, image: CGImage, name: String, camera: CameraModel) throws {
        library = try libraryStore.save(png, name: name)
        if let entry = library.first { activate(image, entry: entry, camera: camera) }
    }

    private func activate(_ image: CGImage, entry: GeneratedBackground, camera: CameraModel) {
        camera.applyBackground(image, name: entry.name, libraryID: entry.id)
        defaults.set(entry.id.uuidString, forKey: Self.lastBackgroundKey)
        libraryError = nil
    }

    func save(_ profile: BackgroundProfile, imports: [BackgroundAssetImport]) throws {
        profiles = try store.save(profile, importing: imports)
        selectedProfileID = profile.id
        error = nil
    }

    func deleteSelectedProfile() {
        guard let selectedProfileID, !isGenerating else { return }
        do {
            profiles = try store.delete(selectedProfileID)
            self.selectedProfileID = profiles.first?.id
            error = nil
        } catch { self.error = error.localizedDescription }
    }

    func generate(camera: CameraModel) {
        guard let profile = selectedProfile, !isGenerating else { return }
        let context = context
        let address = serverAddress
        let automaticallyStartServer = automaticallyStartServer
        error = nil
        isGenerating = true
        generation = Task {
            defer { isGenerating = false; generation = nil }
            do {
                let data = try await client.generate(profile: profile, context: context, store: store,
                                                     address: address, automaticallyStartServer: automaticallyStartServer) { self.status = $0 }
                try Task.checkCancellation()
                guard let image = NSImage(data: data),
                      let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
                    throw BackgroundError.message("Das erzeugte Bild konnte nicht geöffnet werden.")
                }
                let bitmap = NSBitmapImageRep(cgImage: cgImage)
                guard let png = bitmap.representation(using: .png, properties: [:]) else {
                    throw BackgroundError.message("Der Hintergrund konnte nicht gespeichert werden.")
                }
                try saveAndActivate(png, image: cgImage, name: "\(profile.name) · generiert", camera: camera)
                generatedImage = image
                status = "In der Mediathek gespeichert und aktiviert."
            } catch {
                if Task.isCancelled { status = "Generierung abgebrochen." }
                else { self.error = "Hintergrund konnte nicht erzeugt werden: \(error.localizedDescription)"; status = "" }
            }
        }
    }

    func cancel() async {
        await client.interrupt()
        generation?.cancel()
    }

    func shutdown() { generation?.cancel(); client.shutdown() }

    static func importAssets(_ urls: [URL]) throws -> [BackgroundAssetImport] {
        try urls.map { url in
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url)
            guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
                  let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
                throw BackgroundError.message("„\(url.lastPathComponent)“ ist kein lesbares Bild.")
            }
            return BackgroundAssetImport(name: url.lastPathComponent, data: png, fileExtension: "png")
        }
    }
}
