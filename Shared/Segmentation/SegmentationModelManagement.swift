import Darwin
import Foundation

struct ManagedSegmentationModel: Identifiable, Equatable, Sendable {
    enum Status: Equatable, Sendable {
        case unchecked
        case verified
        case missing
        case damaged(String)
    }

    var id: String { model.id }
    let model: InstalledSegmentationModel
    let byteCount: Int64
    var status: Status
}

/// Catalog repairs cannot be supplied by the file importer. Only the downloader can produce this value.
struct DownloadedSegmentationModel: Sendable {
    let file: URL
    let catalogID: String

    init(_ model: DownloadableSegmentationModel, using downloader: SegmentationModelDownloader = .init(),
         progress: @escaping @Sendable (Double) -> Void) async throws {
        file = try await downloader.download(model, progress: progress)
        catalogID = model.id
    }

    func remove() {
        try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
    }
}

enum SegmentationManagementError: LocalizedError {
    case busy, activeModel, changedModel, unknownModel

    var errorDescription: String? {
        switch self {
        case .busy: "In der Modellbibliothek läuft bereits ein Vorgang. Bitte warte kurz."
        case .activeModel: "Dieses Modell ist aktiv. Wechsle zuerst zu einem anderen Modell."
        case .changedModel: "Die Modellkopie wurde zwischenzeitlich geändert. Bitte versuche es erneut."
        case .unknownModel: "Das Modell ist nicht mehr in der BetterCam-Bibliothek. Bitte prüfe die installierten Modelle."
        }
    }
}

/// A scene carries only the chosen profile. Never persist URLs from scene files as live model locations.
struct PreparedSegmentationScene: Sendable {
    fileprivate let snapshot: SegmentationConfiguration
    fileprivate let model: InstalledSegmentationModel?
    fileprivate let revision: ModelPackageRevision?
}

/// A repair preserves the path but replaces the folder. Detect a removed or replaced bundle before commit.
struct ModelPackageRevision: Equatable, Sendable {
    let fileNumber: UInt64
    let modified: Date

    init(_ model: InstalledSegmentationModel) throws {
        let attributes = try FileManager.default.attributesOfItem(atPath: model.modelURL.path)
        guard let number = attributes[.systemFileNumber] as? NSNumber, let date = attributes[.modificationDate] as? Date else {
            throw SegmentationManagementError.changedModel
        }
        fileNumber = number.uint64Value
        modified = date
    }
}

extension SegmentationModelStore {
    /// Metadata is cheap to inspect. Predictions are opt-in so opening Settings cannot stall a video call.
    func managedModels() throws -> [ManagedSegmentationModel] {
        try registeredModels().map { model in
            let url = model.modelURL
            guard FileManager.default.fileExists(atPath: url.path) else {
                return .init(model: model, byteCount: 0, status: .missing)
            }
            do {
                let info = try inspectPackage(at: url)
                let status: ManagedSegmentationModel.Status
                if info.hasExternalLinks { status = .damaged(SegmentationModelStoreError.externalReference.localizedDescription) }
                else if info.byteCount == 0 { status = .damaged("Der Modellordner ist leer.") }
                else { status = .unchecked }
                return .init(model: model, byteCount: info.byteCount, status: status)
            } catch {
                return .init(model: model, byteCount: 0, status: .damaged(error.localizedDescription))
            }
        }
    }

    func repair(_ model: InstalledSegmentationModel, from source: URL) throws {
        guard model.catalogID == nil else { throw SegmentationManagementError.unknownModel }
        try replace(model, from: source)
    }

    func repair(_ model: InstalledSegmentationModel, using download: DownloadedSegmentationModel) throws {
        guard model.catalogID == download.catalogID else { throw SegmentationManagementError.unknownModel }
        try replace(model, from: download.file)
    }

    /// Always stage the replacement beside the installed package. The old copy survives even a failed prediction.
    private func replace(_ model: InstalledSegmentationModel, from source: URL) throws {
        let settings = try checkEditable(model)
        let previous = FileManager.default.fileExists(atPath: model.modelURL.path) ? try ModelPackageRevision(model) : nil
        let id = UUID().uuidString
        let staging = models.appendingPathComponent("\(id).mlmodelc")
        defer { try? FileManager.default.removeItem(at: staging) }
        try copyModel(from: source, to: staging)
        // The temporary UUID has no profile of its own. Test the settings the replacement will inherit.
        try validate(.init(id: id, catalogID: model.catalogID, name: model.name, modelURL: staging), settings: settings)
        try Task.checkCancellation()
        guard try checkEditable(model) == settings else { throw SegmentationManagementError.changedModel }
        if let previous, try ModelPackageRevision(model) != previous { throw SegmentationManagementError.changedModel }
        // No unlink/rename gap. If the destination is missing, never overwrite a file that appears in the meantime.
        let flags = previous == nil ? RENAME_EXCL : RENAME_SWAP
        guard renamex_np(staging.path, model.modelURL.path, UInt32(flags)) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }

    /// Move only known library entries aside until the manifest commit succeeds.
    @discardableResult
    func delete(_ model: InstalledSegmentationModel) throws -> SegmentationConfiguration {
        _ = try checkEditable(model)
        let files = FileManager.default
        let originals = [model.modelURL, sidecar(model)].filter { files.fileExists(atPath: $0.path) }
        // A missing legacy model can be registered solely in configuration.json, even without Models/.
        guard !originals.isEmpty else { return try removeProfile(for: model) }
        let holding = models.appendingPathComponent(".remove-\(UUID().uuidString)", isDirectory: true)
        try files.createDirectory(at: holding, withIntermediateDirectories: false)
        var moved: [(original: URL, copy: URL)] = []
        let next: SegmentationConfiguration
        do {
            for url in originals {
                let copy = holding.appendingPathComponent(url.lastPathComponent)
                try files.moveItem(at: url, to: copy)
                moved.append((url, copy))
            }
            next = try removeProfile(for: model)
        } catch {
            // Keep the staging directory intact if even rollback fails.
            for pair in moved.reversed() { try files.moveItem(at: pair.copy, to: pair.original) }
            try? files.removeItem(at: holding)
            throw error
        }
        try? files.removeItem(at: holding)
        return next
    }

    private func sidecar(_ model: InstalledSegmentationModel) -> URL {
        models.appendingPathComponent("\(model.id).json")
    }

    private func checkEditable(_ model: InstalledSegmentationModel) throws -> ModelInferenceSettings {
        // IDs alone are insufficient. Match the complete stored record and never replace unrelated files.
        guard try registeredModels().contains(model) else { throw SegmentationManagementError.unknownModel }
        let metadata = sidecar(model)
        guard !isLink(metadata), !isLink(model.modelURL) else { throw SegmentationModelStoreError.invalidModelLocation }
        if FileManager.default.fileExists(atPath: metadata.path) {
            guard try metadata.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true,
                  try JSONDecoder().decode(InstalledSegmentationModel.self, from: Data(contentsOf: metadata)) == model
            else { throw SegmentationManagementError.changedModel }
        }
        if FileManager.default.fileExists(atPath: model.modelURL.path) {
            guard try model.modelURL.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true
            else { throw SegmentationModelStoreError.invalidModelLocation }
        }
        let current = try loadForEditing().configuration
        guard current.provider != .custom || current.customModelURL?.lastPathComponent != model.modelURL.lastPathComponent else {
            throw SegmentationManagementError.activeModel
        }
        return current.inferenceProfiles[model.modelURL.lastPathComponent] ?? .init()
    }

    /// Perform the expensive prediction on a worker, before any camera or setting is changed.
    func prepareScene(_ snapshot: SegmentationConfiguration) throws -> PreparedSegmentationScene {
        guard snapshot.provider == .custom else {
            return PreparedSegmentationScene(snapshot: snapshot, model: nil, revision: nil)
        }
        guard let filename = snapshot.customModelURL?.lastPathComponent,
              let model = try installedModels().first(where: { $0.modelURL.lastPathComponent == filename }) else {
            throw SegmentationManagementError.unknownModel
        }
        let revision = try ModelPackageRevision(model)
        try validate(model, settings: snapshot.inferenceSettings)
        return PreparedSegmentationScene(snapshot: snapshot, model: model, revision: revision)
    }

    func applyScene(_ prepared: PreparedSegmentationScene, preserving current: SegmentationConfiguration) throws
        -> SegmentationConfiguration {
        let snapshot = prepared.snapshot
        var next = current
        next.provider = snapshot.provider
        next.appleSettings = snapshot.appleSettings.sanitized
        next.appleAccessories = snapshot.appleAccessories
        if let model = prepared.model {
            guard try installedModels().contains(model), try ModelPackageRevision(model) == prepared.revision else {
                throw SegmentationManagementError.changedModel
            }
            next.customModelURL = model.modelURL
            next.customModelName = model.name
        }
        next.inferenceSettings = snapshot.inferenceSettings
        next.maskSettings = snapshot.maskSettings
        try save(next)
        return next
    }
}
