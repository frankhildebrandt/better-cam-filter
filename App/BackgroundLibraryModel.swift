import AppKit
import Combine

@MainActor
final class BackgroundLibraryModel: ObservableObject {
    @Published private(set) var contents = BackgroundLibrary() {
        didSet { refreshQuickAccess() }
    }
    @Published var quickScope: BackgroundFilter.Scope? {
        didSet {
            defaults.set(quickScope.flatMap { try? JSONEncoder().encode($0) }, forKey: Self.scopeKey)
            refreshQuickAccess()
        }
    }
    private(set) var quickAccess: [GeneratedBackground] = []
    @Published private(set) var isImporting = false
    @Published var error: String?
    private let store: BackgroundLibraryStore
    private static let scopeKey = "backgroundQuickScope"
    private let defaults: UserDefaults
    @Published private var selection: Task<Void, Never>?
    var isLoadingImage: Bool { isImporting || selection != nil }
    var onTrash: ((Set<UUID>) -> Void)?

    init(directory: URL = BackgroundProfileStore.applicationStore.directory, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        store = BackgroundLibraryStore(directory: directory)
        do { contents = try store.load() }
        catch { self.error = "Mediathek konnte nicht geladen werden: \(error.localizedDescription)" }
        quickScope = defaults.data(forKey: Self.scopeKey).flatMap { try? JSONDecoder().decode(BackgroundFilter.Scope.self, from: $0) }
        refreshQuickAccess()
    }

    /// Recompute on library or filter changes, independently of camera preview updates.
    private func refreshQuickAccess() {
        let valid = quickScope?.quickSelection(in: contents)
        if quickScope != valid { quickScope = valid; return }
        quickAccess = valid.map { BackgroundFilter(scope: $0).results(in: contents) } ?? contents.quickAccess
    }

    func reload() throws {
        contents = try store.load()
        error = nil
    }

    func imageURL(_ entry: GeneratedBackground) -> URL { store.imageURL(entry) }

    func validatedImageURL(_ entry: GeneratedBackground) throws -> URL {
        guard contents.images.contains(where: { $0.id == entry.id && $0.isTrashed == entry.isTrashed }) else {
            throw BackgroundError.message("Dieses Bild ist nicht mehr in der Mediathek.")
        }
        return try store.validatedImageURL(entry)
    }

    func libraryFileSizes() async throws -> [UUID: Int64] {
        try await BackgroundImages.shared.fileSizes(for: contents.images, in: store)
    }

    func exportPNG(_ entry: GeneratedBackground) async throws -> Data {
        try await BackgroundImages.shared.exportPNG(entry, from: store)
    }

    /// The browser only imports. The main window also activates a single selection.
    func importImages(_ urls: [URL], folderID: UUID? = nil, activateWith camera: CameraModel? = nil) {
        Task { await importBatch(urls, folderID: folderID, activateWith: camera) }
    }

    func importBatch(_ urls: [URL], folderID: UUID?, activateWith camera: CameraModel?) async {
        guard !isLoadingImage else { return }
        let revision = camera?.backgroundRevision
        isImporting = true
        error = nil
        defer { isImporting = false }
        var failures: [String] = []
        for url in urls {
            do {
                let image = try await BackgroundImages.shared.prepare(url)
                let activate = urls.count == 1 && selection == nil && revision == camera?.backgroundRevision
                try add(image, name: url.deletingPathExtension().lastPathComponent, folderID: folderID,
                        activateWith: activate ? camera : nil)
            } catch {
                if Task.isCancelled { return }
                failures.append("„\(url.lastPathComponent)“: \(error.localizedDescription)")
            }
        }
        if let first = failures.first {
            error = failures.count == 1 ? first : "\(failures.count) Bilder konnten nicht importiert werden. \(first)"
        }
    }

    func add(_ image: BackgroundImages.Prepared, name: String, folderID: UUID? = nil, generated: Bool = false,
             activateWith camera: CameraModel?) throws {
        try Task.checkCancellation()
        contents = try store.save(image.png, name: name, folderID: folderID, isGenerated: generated)
        error = nil
        camera?.applyBackground(image.image, name: name, libraryID: contents.images.first?.id)
    }

    func select(_ entry: GeneratedBackground, camera: CameraModel) {
        selection?.cancel()
        let revision = camera.backgroundRevision
        selection = Task {
            defer { if !Task.isCancelled { selection = nil } }
            do {
                guard !entry.isTrashed else { throw BackgroundError.message("Das Bild liegt im Papierkorb.") }
                let image = try await BackgroundImages.shared.readPNG(validatedImageURL(entry))
                guard !Task.isCancelled, revision == camera.backgroundRevision,
                      let current = contents.images.first(where: { $0.id == entry.id }), !current.isTrashed else { return }
                camera.applyBackground(image, name: current.name, libraryID: current.id)
                error = nil
            } catch {
                if !Task.isCancelled { self.error = "„\(entry.name)“ konnte nicht geöffnet werden." }
            }
        }
    }

    @discardableResult
    func update(_ change: (inout BackgroundLibrary) throws -> Void) -> Bool {
        do {
            contents = try store.update(change)
            error = nil
            return true
        } catch { self.error = error.localizedDescription; return false }
    }

    @discardableResult
    func edit(_ ids: Set<UUID>, camera: CameraModel, change: (inout GeneratedBackground) -> Void) -> Bool {
        let success = update { library in
            try library.edit(ids, change)
            if let id = camera.backgroundLibraryID,
               library.images.contains(where: { $0.id == id && $0.isTrashed }) {
                throw BackgroundError.message("Das ausgewählte Bild ist geschützt. Wähle zuerst einen anderen Hintergrund.")
            }
        }
        guard success else { return false }
        let trashed = contents.images.filter { ids.contains($0.id) && $0.isTrashed }
        if !trashed.isEmpty { onTrash?(Set(trashed.map(\.id))) }
        if let id = camera.backgroundLibraryID, ids.contains(id) {
            let entry = contents.images.first { $0.id == id && !$0.isTrashed }
            camera.updateBackgroundName(entry?.name)
        }
        return true
    }

    func purge(_ ids: Set<UUID>) {
        do {
            contents = try store.purge(ids)
            error = nil
        } catch {
            if let current = try? store.load() { contents = current }
            self.error = error.localizedDescription
        }
    }
}

/// Share the image worker so file inspection and PNG validation stay off the UI thread.
private extension BackgroundImages {
    func fileSizes(for entries: [GeneratedBackground], in store: BackgroundLibraryStore) throws -> [UUID: Int64] {
        try store.fileSizes(for: entries)
    }

    func exportPNG(_ entry: GeneratedBackground, from store: BackgroundLibraryStore) throws -> Data {
        try Task.checkCancellation()
        return try store.exportPNG(entry)
    }
}
