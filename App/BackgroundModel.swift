import AppKit
import Combine

@MainActor
final class BackgroundModel: ObservableObject {
    enum ConnectionCheck: Equatable {
        case idle, checking, connected, failed(String)
    }

    @Published private(set) var profiles: [BackgroundProfile] = []
    @Published var selectedProfileID: UUID? {
        didSet {
            defaults.set(selectedProfileID?.uuidString, forKey: "backgroundProfileID")
            if oldValue != selectedProfileID {
                context = ""
                resetResult()
            }
        }
    }
    @Published var context = ""
    @Published var automaticallyStartServer: Bool {
        didSet {
            defaults.set(automaticallyStartServer, forKey: "codexAutomaticallyStartServer")
            connectionCheck = .idle
        }
    }
    @Published var serverAddress: String {
        didSet {
            // Keep invalid input in the text field only. In particular, never persist pasted credentials.
            let address = Self.validatedAddress(serverAddress)
            if !address.isEmpty { defaults.set(address, forKey: "codexServerAddress") }
            connectionCheck = .idle
        }
    }
    @Published private(set) var connectionCheck = ConnectionCheck.idle
    @Published private(set) var isGenerating = false
    @Published private(set) var status = ""
    @Published private(set) var error: String?
    @Published private(set) var generatedImage: NSImage?
    @Published private var unsaved: (image: BackgroundImages.Prepared, name: String)?
    @Published private(set) var library: [GeneratedBackground] = []
    @Published private(set) var libraryError: String?
    @Published private(set) var isLoadingImage = false
    private let defaults: UserDefaults
    private let store: BackgroundProfileStore
    private let libraryStore: BackgroundLibraryStore
    private let client: CodexBackgroundClient
    private var generation: Task<Void, Never>?
    private var generatedEntryID: UUID?

    var selectedProfile: BackgroundProfile? { profiles.first { $0.id == selectedProfileID } }
    var isCheckingConnection: Bool { connectionCheck == .checking }
    var invalidAddress: Bool { !automaticallyStartServer && Self.validatedAddress(serverAddress).isEmpty }
    var hasUnsavedImage: Bool { unsaved != nil }
    var canGenerate: Bool { selectedProfile != nil && !invalidAddress && !isGenerating && !isCheckingConnection && !hasUnsavedImage }

    init(store: BackgroundProfileStore = .applicationStore, defaults: UserDefaults = .standard,
         client: CodexBackgroundClient = CodexBackgroundClient()) {
        self.defaults = defaults
        self.store = store
        self.client = client
        libraryStore = BackgroundLibraryStore(directory: store.directory)
        automaticallyStartServer = defaults.object(forKey: "codexAutomaticallyStartServer") as? Bool ?? true
        let savedAddress = defaults.string(forKey: "codexServerAddress") ?? "ws://127.0.0.1:4500"
        serverAddress = Self.validatedAddress(savedAddress)
        if savedAddress != serverAddress { defaults.set(serverAddress, forKey: "codexServerAddress") }
        do {
            profiles = try store.load()
            let saved = defaults.string(forKey: "backgroundProfileID").flatMap(UUID.init(uuidString:))
            selectedProfileID = profiles.first(where: { $0.id == saved })?.id ?? profiles.first?.id
        } catch { self.error = "Profile konnten nicht geladen werden: \(error.localizedDescription)" }
        do { library = try libraryStore.load() }
        catch { libraryError = "Mediathek konnte nicht geladen werden: \(error.localizedDescription)" }
    }

    private static func validatedAddress(_ address: String) -> String {
        (try? CodexBackgroundClient.endpoint(address.trimmingCharacters(in: .whitespacesAndNewlines)))?.absoluteString ?? ""
    }

    func checkConnection() async {
        guard !isGenerating, !isCheckingConnection, !invalidAddress else { return }
        connectionCheck = .checking
        let result: ConnectionCheck
        do {
            try await client.checkConnection(address: Self.validatedAddress(serverAddress),
                                             automaticallyStartServer: automaticallyStartServer)
            result = .connected
        } catch is CancellationError {
            result = .idle
        } catch {
            result = .failed(error.localizedDescription)
        }
        if isCheckingConnection { connectionCheck = result }
    }

    func imageURL(_ entry: GeneratedBackground) -> URL { libraryStore.imageURL(entry) }

    func validatedImageURL(_ entry: GeneratedBackground) throws -> URL {
        guard library.contains(where: { $0.id == entry.id }) else {
            throw BackgroundError.message("Dieses Bild ist nicht mehr in der Mediathek.")
        }
        return try libraryStore.validatedImageURL(entry)
    }

    func libraryFileSizes() async throws -> [UUID: Int64] {
        try await BackgroundImages.shared.fileSizes(for: library, in: libraryStore)
    }

    func exportPNG(_ entry: GeneratedBackground) async throws -> Data {
        try await BackgroundImages.shared.exportPNG(entry, from: libraryStore)
    }

    func toggleFavorite(_ entry: GeneratedBackground) {
        do {
            library = try libraryStore.setFavorite(!entry.isFavorite, for: entry.id)
            libraryError = nil
        } catch { libraryError = "Favorit konnte nicht geändert werden. \(error.localizedDescription)" }
    }

    func deleteBackground(_ entry: GeneratedBackground, camera: CameraModel) {
        // A selection may have changed since the confirmation dialog appeared.
        guard !isLoadingImage, camera.backgroundLibraryID != entry.id else {
            libraryError = "Das ausgewählte Bild ist geschützt. Wähle zuerst einen anderen Hintergrund."
            return
        }
        do {
            library = try libraryStore.delete(entry.id)
            if generatedEntryID == entry.id { resetResult() }
            libraryError = nil
        } catch { libraryError = "„\(entry.name)“ konnte nicht gelöscht werden. \(error.localizedDescription)" }
    }

    func references(for profile: BackgroundProfile, pending: [BackgroundAssetImport] = []) throws -> BackgroundReferences {
        try store.references(profile.assets, pending: pending)
    }

    func importBackground(_ url: URL, camera: CameraModel) async {
        guard !isLoadingImage else { return }
        let selection = camera.backgroundRevision
        isLoadingImage = true
        defer { isLoadingImage = false }
        do {
            let prepared = try await BackgroundImages.shared.prepare(url)
            try saveBackground(prepared, name: url.deletingPathExtension().lastPathComponent,
                               applyTo: selection == camera.backgroundRevision ? camera : nil)
        } catch { if !Task.isCancelled { libraryError = error.localizedDescription } }
    }

    func select(_ entry: GeneratedBackground, camera: CameraModel) async {
        guard !isLoadingImage else { return }
        let selection = camera.backgroundRevision
        isLoadingImage = true
        defer { isLoadingImage = false }
        do {
            let image = try await BackgroundImages.shared.readPNG(validatedImageURL(entry))
            try Task.checkCancellation()
            guard selection == camera.backgroundRevision else { return }
            camera.applyBackground(image, name: entry.name, libraryID: entry.id)
            libraryError = nil
        } catch {
            if !Task.isCancelled { libraryError = "„\(entry.name)“ konnte nicht geöffnet werden." }
        }
    }

    private func saveBackground(_ prepared: BackgroundImages.Prepared, name: String, applyTo camera: CameraModel?) throws {
        try Task.checkCancellation()
        library = try libraryStore.save(prepared.png, name: name)
        libraryError = nil
        camera?.applyBackground(prepared.image, name: name, libraryID: library.first?.id)
    }

    func save(_ profile: BackgroundProfile, imports: [BackgroundAssetImport]) throws {
        guard !isGenerating else { throw BackgroundError.message("Bitte die laufende Generierung abwarten oder abbrechen.") }
        profiles = try store.save(profile, importing: imports)
        selectedProfileID = profile.id
        resetResult()
    }

    func deleteProfile(_ id: UUID) {
        guard !isGenerating else { return }
        do {
            profiles = try store.delete(id)
            if selectedProfileID == id { selectedProfileID = profiles.first?.id }
            if !hasUnsavedImage { error = nil }
        } catch { self.error = error.localizedDescription }
    }

    private func resetResult() {
        guard !hasUnsavedImage else { return }
        error = nil
        generatedEntryID = nil
        generatedImage = nil
        status = ""
    }

    func generate(camera: CameraModel) {
        guard canGenerate, let profile = selectedProfile else { return }
        resetResult()
        do {
            // Avoid using a generation when a broken manifest would prevent saving the image.
            _ = try libraryStore.load()
        } catch {
            self.error = "Bitte zuerst die Mediathek prüfen. Sie konnte nicht gelesen werden. \(error.localizedDescription)"
            return
        }
        let context = context
        let address = Self.validatedAddress(serverAddress)
        let automaticallyStartServer = automaticallyStartServer
        let selection = camera.backgroundRevision
        status = "Bereite Hintergrund vor …"
        isGenerating = true
        generation = Task {
            defer { isGenerating = false; generation = nil }
            do {
                let data = try await client.generate(profile: profile, context: context, store: store,
                                                     address: address, automaticallyStartServer: automaticallyStartServer) { self.status = $0 }
                let prepared = try await BackgroundImages.shared.prepare(data)
                try Task.checkCancellation()
                // A manual selection or switching the filter off takes precedence over a delayed result.
                let activate = !isLoadingImage && selection == camera.backgroundRevision
                generatedImage = NSImage(cgImage: prepared.image, size: .zero)
                let name = "\(profile.name) · generiert"
                do {
                    try saveBackground(prepared, name: name, applyTo: activate ? camera : nil)
                    generatedEntryID = library.first?.id
                } catch {
                    unsaved = (prepared, name)
                    status = ""
                    self.error = "„\(name)“ konnte nicht gespeichert werden. \(error.localizedDescription)"
                    return
                }
                status = activate ? "In der Mediathek gespeichert und aktiviert."
                                  : "In der Mediathek gespeichert. Deine aktuelle Auswahl bleibt bestehen."
            } catch {
                if Task.isCancelled || error is CancellationError { status = "Generierung abgebrochen." }
                else { self.error = "Hintergrund konnte nicht erzeugt werden: \(error.localizedDescription)"; status = "" }
            }
        }
    }

    func retrySave() {
        guard let unsaved else { return }
        do {
            try saveBackground(unsaved.image, name: unsaved.name, applyTo: nil)
            generatedEntryID = library.first?.id
            self.unsaved = nil
            error = nil
            status = "„\(unsaved.name)“ wurde in der Mediathek gespeichert."
        } catch {
            self.error = "„\(unsaved.name)“ konnte nicht gespeichert werden. \(error.localizedDescription)"
        }
    }

    func discardUnsavedImage() {
        unsaved = nil
        resetResult()
    }

    func cancel() async {
        // Interrupt may suspend past the end of this run. Never cancel a subsequent one.
        guard let generation else { return }
        await client.interrupt()
        generation.cancel()
    }

    func shutdown() { generation?.cancel(); client.shutdown() }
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
