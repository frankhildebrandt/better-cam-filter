import AppKit
import Combine
import ImageIO
import UniformTypeIdentifiers

@MainActor
final class BackgroundModel: ObservableObject {
    @Published private(set) var profiles: [BackgroundProfile] = []
    @Published var selectedProfileID: UUID? {
        didSet { UserDefaults.standard.set(selectedProfileID?.uuidString ?? "", forKey: "backgroundProfileID") }
    }
    @Published var context = ""
    @Published var design = BackgroundDesign()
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
    let library = BackgroundLibraryModel()
    private let store = BackgroundProfileStore.applicationStore
    private let client = CodexBackgroundClient()
    private var generation: Task<Void, Never>?

    var selectedProfile: BackgroundProfile? { profiles.first { $0.id == selectedProfileID } }

    init() {
        do {
            profiles = try store.load()
            let saved = UserDefaults.standard.string(forKey: "backgroundProfileID")
            selectedProfileID = saved == nil ? profiles.first?.id : profiles.first { $0.id.uuidString == saved }?.id
        } catch { self.error = "Profile konnten nicht geladen werden: \(error.localizedDescription)" }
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

    func generate(camera: CameraModel, context: String, name: String, activate: Bool) {
        guard !isGenerating else { return }
        let profile = selectedProfile ?? BackgroundProfile()
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback = design.scene?.rawValue ?? (profile.isValid ? profile.name : "Freier Entwurf")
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
                let image = try await BackgroundImage.decode(data)
                try Task.checkCancellation()
                try library.add(image, name: title.isEmpty ? fallback : title, generated: true,
                                activateWith: activate ? camera : nil)
                generatedImage = NSImage(cgImage: image.image, size: .zero)
                status = activate ? "In der Mediathek gespeichert und aktiviert." : "In der Mediathek gespeichert."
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
