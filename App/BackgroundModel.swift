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
            defaults.set(selectedProfileID?.uuidString ?? "", forKey: "backgroundProfileID")
            if oldValue != selectedProfileID {
                context = ""
                resetResult()
            }
        }
    }
    @Published var context = ""
    @Published var design = BackgroundDesign()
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
    let library: BackgroundLibraryModel
    var isLoadingImage: Bool { library.isLoadingImage }
    private let defaults: UserDefaults
    private let store: BackgroundProfileStore
    private let client: CodexBackgroundClient
    private var generation: Task<Void, Never>?
    private var generatedEntryID: UUID?

    var selectedProfile: BackgroundProfile? { profiles.first { $0.id == selectedProfileID } }
    var isCheckingConnection: Bool { connectionCheck == .checking }
    var invalidAddress: Bool { !automaticallyStartServer && Self.validatedAddress(serverAddress).isEmpty }
    var hasUnsavedImage: Bool { unsaved != nil }
    var canGenerate: Bool {
        design.canGenerate(notes: context, profile: selectedProfile)
            && !invalidAddress && !isGenerating && !isCheckingConnection && !hasUnsavedImage
    }

    init(store: BackgroundProfileStore = .applicationStore, defaults: UserDefaults = .standard,
         client: CodexBackgroundClient = CodexBackgroundClient()) {
        self.defaults = defaults
        self.store = store
        self.client = client
        library = BackgroundLibraryModel(directory: store.directory, defaults: defaults)
        automaticallyStartServer = defaults.object(forKey: "codexAutomaticallyStartServer") as? Bool ?? true
        let savedAddress = defaults.string(forKey: "codexServerAddress") ?? "ws://127.0.0.1:4500"
        serverAddress = Self.validatedAddress(savedAddress)
        if savedAddress != serverAddress { defaults.set(serverAddress, forKey: "codexServerAddress") }
        do {
            profiles = try store.load()
            let saved = defaults.string(forKey: "backgroundProfileID")
            selectedProfileID = saved == "" ? nil : profiles.first { $0.id.uuidString == saved }?.id ?? profiles.first?.id
        } catch { self.error = "Profile konnten nicht geladen werden: \(error.localizedDescription)" }
        library.onTrash = { [weak self] ids in
            guard let self, let id = self.generatedEntryID, ids.contains(id) else { return }
            self.resetResult()
        }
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

    func references(for profile: BackgroundProfile, pending: [BackgroundAssetImport] = []) throws -> BackgroundReferences {
        try store.references(profile.assets, pending: pending)
    }

    func importBackground(_ url: URL, camera: CameraModel) async {
        await library.importBatch([url], folderID: library.quickScope?.folderID, activateWith: camera)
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

    func generate(camera: CameraModel, activate: Bool = true) {
        guard canGenerate else { return }
        resetResult()
        do {
            // Avoid using a generation when a broken manifest would prevent saving the image.
            try library.reload()
        } catch {
            self.error = "Bitte zuerst die Mediathek prüfen. Sie konnte nicht gelesen werden. \(error.localizedDescription)"
            return
        }
        let profile = selectedProfile ?? BackgroundProfile()
        let context = design.context(notes: self.context)
        let title = design.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback = design.scene?.rawValue ?? (profile.isValid ? "\(profile.name) · generiert" : "Freier Entwurf")
        let name = title.isEmpty ? fallback : title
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
                let shouldActivate = activate && !isLoadingImage && selection == camera.backgroundRevision
                generatedImage = NSImage(cgImage: prepared.image, size: .zero)
                do {
                    try library.add(prepared, name: name, generated: true, activateWith: shouldActivate ? camera : nil)
                    generatedEntryID = library.contents.images.first?.id
                } catch {
                    unsaved = (prepared, name)
                    status = ""
                    self.error = "„\(name)“ konnte nicht gespeichert werden. \(error.localizedDescription)"
                    return
                }
                status = shouldActivate ? "In der Mediathek gespeichert und aktiviert."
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
            try library.add(unsaved.image, name: unsaved.name, generated: true, activateWith: nil)
            generatedEntryID = library.contents.images.first?.id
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
