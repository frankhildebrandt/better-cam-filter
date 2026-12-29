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
    private var selection: Task<Void, Never>?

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

    func imageURL(_ entry: GeneratedBackground) -> URL { store.imageURL(entry) }

    /// A library import never changes the live camera. The main window activates a single import.
    func importImages(_ urls: [URL], folderID: UUID? = nil, activateWith camera: CameraModel? = nil) {
        guard !isImporting else { return }
        isImporting = true
        error = nil
        Task {
            defer { isImporting = false }
            var failures: [String] = []
            for url in urls {
                do {
                    let decoded = try await BackgroundImage.read(url)
                    try add(decoded, name: url.deletingPathExtension().lastPathComponent, folderID: folderID,
                            activateWith: urls.count == 1 ? camera : nil)
                } catch { failures.append("„\(url.lastPathComponent)“: \(error.localizedDescription)") }
            }
            if let first = failures.first {
                error = failures.count == 1 ? first : "\(failures.count) Bilder konnten nicht importiert werden. \(first)"
            }
        }
    }

    func add(_ image: BackgroundImage, name: String, folderID: UUID? = nil, generated: Bool = false,
             activateWith camera: CameraModel?) throws {
        contents = try store.save(image.png, name: name, folderID: folderID, isGenerated: generated)
        error = nil
        if let camera {
            selection?.cancel()
            camera.applyBackground(image.image, name: name, libraryID: contents.images.first?.id)
        }
    }

    func select(_ entry: GeneratedBackground, camera: CameraModel) {
        selection?.cancel()
        selection = Task {
            do {
                let image = try await BackgroundImage.load(imageURL(entry))
                guard !Task.isCancelled, let current = contents.images.first(where: { $0.id == entry.id }),
                      !current.isTrashed else { return }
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
            if camera.backgroundEnabled, let id = camera.backgroundLibraryID,
               library.images.contains(where: { $0.id == id && $0.isTrashed }) {
                throw BackgroundError.message("Wähle zuerst einen anderen Hintergrund oder schalte den Filter aus.")
            }
        }
        if success, let id = camera.backgroundLibraryID, ids.contains(id) {
            let entry = contents.images.first { $0.id == id && !$0.isTrashed }
            camera.updateBackgroundName(entry?.name)
        }
        return success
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
