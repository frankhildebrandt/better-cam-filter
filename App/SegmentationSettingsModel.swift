import Combine
import Foundation

@MainActor
final class SegmentationSettingsModel: ObservableObject {
    @Published private(set) var configuration = SegmentationConfiguration()
    @Published private(set) var isImporting = false
    @Published private(set) var installedModels: [InstalledSegmentationModel] = []
    @Published private(set) var managedModels: [ManagedSegmentationModel] = []
    @Published private(set) var busyModelID: String?
    @Published private(set) var isPreparingScene = false
    @Published private(set) var downloadingModelID: String?
    @Published private(set) var downloadProgress = 0.0
    @Published private(set) var error: String?
    private var store: SegmentationModelStore?
    var comparisonStore: SegmentationModelStore? { store }
    private var downloadTask: Task<Void, Never>?
    private var inventoryRequest = UUID()

    var isBusy: Bool { isImporting || downloadingModelID != nil || busyModelID != nil || isPreparingScene }

    init(store suppliedStore: SegmentationModelStore? = nil, defaults: UserDefaults = .standard) {
        let legacy = AppleAccessorySelection(
            mode: defaults.string(forKey: "segmentationMode").flatMap(SegmentationMode.init(rawValue:)) ?? .foregroundObjects,
            enabled: defaults.object(forKey: "accessoriesEnabled") as? Bool ?? true
        )
        configuration.appleAccessories = legacy
        do {
            let store = try suppliedStore ?? SegmentationModelStore(legacyAppleAccessories: legacy)
            self.store = store
            do {
                let loaded = try store.loadForEditing()
                configuration = loaded.configuration
                if let warning = loaded.warning {
                    error = "\(warning.localizedDescription) \(configuration.provider.title) ist aktiv."
                }
            } catch { self.error = error.localizedDescription }
            installedModels = try store.installedModels()
            if configuration.provider == .custom, !configuration.hasMaskSettings,
               let model = installedModels.first(where: { $0.modelURL == configuration.customModelURL }) {
                configuration.maskSettings = SegmentationModelCatalog.defaultMaskSettings(for: model.catalogID)
                try store.save(configuration)
            }
        } catch { self.error = error.localizedDescription }
    }

    func select(_ provider: SegmentationProvider) {
        if provider == .custom {
            if let model = installedModels.first(where: { $0.modelURL == configuration.customModelURL }) {
                select(model)
            }
            return
        }
        var updated = configuration
        updated.provider = provider
        save(updated)
    }

    func apply(_ preset: RecognitionPreset) {
        save(preset.applying(to: configuration))
    }

    func updateAppleAccessories(_ selection: AppleAccessorySelection) {
        var updated = configuration
        updated.appleAccessories = selection
        save(updated)
    }

    func importModel(_ url: URL) async {
        guard !isBusy, let store else { return }
        isImporting = true
        error = nil
        defer { isImporting = false }
        do {
            configuration = try await Task.detached(priority: .userInitiated) {
                try store.importModel(from: url)
            }.value
            await refreshModelLibrary(verified: configuration.customModelURL)
        } catch { self.error = error.localizedDescription }
    }

    func select(_ model: InstalledSegmentationModel) {
        guard !isBusy, let store else { return }
        isImporting = true
        error = nil
        Task {
            defer { isImporting = false }
            do {
                configuration = try await Task.detached(priority: .userInitiated) {
                    try store.select(model)
                }.value
                mark(model, as: .verified)
            } catch {
                await recordFailedCheck(model, error: error)
                self.error = "„\(model.name)“ konnte nicht aktiviert werden. \(error.localizedDescription)"
            }
        }
    }

    func updateMaskSettings(_ settings: CustomMaskSettings) {
        var updated = configuration
        updated.maskSettings = settings
        save(updated)
    }

    func updateAppleSettings(_ settings: AppleRecognitionSettings) {
        var updated = configuration
        updated.appleSettings = settings.sanitized
        save(updated)
    }

    func updateInferenceSettings(_ settings: ModelInferenceSettings) {
        var updated = configuration
        updated.inferenceSettings = settings
        save(updated)
    }

    private func save(_ updated: SegmentationConfiguration) {
        guard !isBusy, let store else { return }
        do {
            try store.save(updated)
            configuration = updated
            error = nil
        } catch { self.error = error.localizedDescription }
    }

    func use(_ model: DownloadableSegmentationModel) {
        guard !isBusy, let store else { return }
        do {
            if let installed = try store.registeredModels().first(where: { $0.catalogID == model.id }) {
                guard FileManager.default.fileExists(atPath: installed.modelURL.path) else {
                    error = "Die Kopie von „\(installed.name)“ fehlt. Unter „Modelle“ kannst du sie erneut laden."
                    return
                }
                select(installed)
                return
            }
        } catch { self.error = error.localizedDescription; return }
        startDownload(model, store: store)
    }

    func prepareScene(_ snapshot: SegmentationConfiguration) async throws -> PreparedSegmentationScene {
        guard !isBusy, let store else { throw SegmentationManagementError.busy }
        try Task.checkCancellation()
        isPreparingScene = true
        defer { isPreparingScene = false }
        let prepared = try await Task.detached(priority: .userInitiated) { try store.prepareScene(snapshot) }.value
        try Task.checkCancellation()
        return prepared
    }

    func applyScene(_ prepared: PreparedSegmentationScene) throws {
        guard !isBusy, let store else { throw SegmentationManagementError.busy }
        try Task.checkCancellation()
        configuration = try store.applyScene(prepared, preserving: configuration)
        error = nil
    }

    func isActive(_ model: InstalledSegmentationModel) -> Bool {
        configuration.provider == .custom && configuration.customModelURL?.lastPathComponent == model.modelURL.lastPathComponent
    }

    func refreshModelLibrary(verified url: URL? = nil) async {
        guard let store else { return }
        let request = UUID()
        inventoryRequest = request
        do {
            let (installed, managed) = try await Task.detached(priority: .utility) {
                let managed = try store.managedModels()
                return (managed.map(\.model).filter(store.isInstalled), managed)
            }.value
            guard inventoryRequest == request else { return }
            installedModels = installed
            managedModels = managed
            if let url, let model = installed.first(where: { $0.modelURL == url }) { mark(model, as: .verified) }
        } catch { if inventoryRequest == request { self.error = error.localizedDescription } }
    }

    private func mark(_ model: InstalledSegmentationModel, as status: ManagedSegmentationModel.Status) {
        if let index = managedModels.firstIndex(where: { $0.model == model }) { managedModels[index].status = status }
    }

    /// An external removal changes the picker and disk usage as well as the status badge.
    private func recordFailedCheck(_ model: InstalledSegmentationModel, error: any Error) async {
        if let failure = error as? SegmentationPreferencesError {
            // A write failure follows a successful prediction. Keep the model available for retry.
            if case .write = failure { mark(model, as: .verified) }
            self.error = failure.localizedDescription
            return
        }
        await refreshModelLibrary()
        if FileManager.default.fileExists(atPath: model.modelURL.path) {
            mark(model, as: .damaged(error.localizedDescription))
        } else {
            mark(model, as: .missing)
        }
    }

    func verify(_ model: InstalledSegmentationModel) async {
        guard !isBusy, let store else { return }
        busyModelID = model.id
        defer { busyModelID = nil }
        error = nil
        do {
            try await Task.detached(priority: .userInitiated) { try store.validate(model) }.value
            mark(model, as: .verified)
        } catch { await recordFailedCheck(model, error: error) }
    }

    func repairCatalogModel(_ model: InstalledSegmentationModel) {
        guard !isBusy, !isActive(model), let store,
              let catalog = SegmentationModelCatalog.models.first(where: { $0.id == model.catalogID }) else { return }
        startDownload(catalog, store: store, replacing: model)
    }

    func repairCustomModel(_ model: InstalledSegmentationModel, from url: URL) async {
        guard !isBusy, !isActive(model), model.catalogID == nil, let store else { return }
        busyModelID = model.id
        defer { busyModelID = nil }
        error = nil
        do {
            try await Task.detached(priority: .userInitiated) { try store.repair(model, from: url) }.value
            configuration = try store.loadForEditing().configuration
            await refreshModelLibrary(verified: model.modelURL)
        } catch { self.error = "„\(model.name)“ konnte nicht repariert werden. \(error.localizedDescription)" }
    }

    func delete(_ model: InstalledSegmentationModel) async {
        guard !isBusy, !isActive(model), let store else { return }
        busyModelID = model.id
        defer { busyModelID = nil }
        error = nil
        do {
            configuration = try await Task.detached(priority: .userInitiated) { try store.delete(model) }.value
            await refreshModelLibrary()
        } catch { self.error = "„\(model.name)“ konnte nicht gelöscht werden. \(error.localizedDescription)" }
    }

    private func startDownload(_ model: DownloadableSegmentationModel, store: SegmentationModelStore,
                               replacing installed: InstalledSegmentationModel? = nil) {
        downloadingModelID = model.id
        downloadProgress = 0
        error = nil
        downloadTask = Task { [weak self] in
            guard let self else { return }
            defer { downloadingModelID = nil; isImporting = false; downloadTask = nil }
            do {
                let download = try await download(model)
                defer { download.remove() }
                try Task.checkCancellation()
                downloadProgress = 1
                isImporting = true
                configuration = try await Task.detached(priority: .userInitiated) {
                    if let installed {
                        try store.repair(installed, using: download)
                        return try store.loadForEditing().configuration
                    }
                    return try store.importModel(from: download.file, displayName: model.title, catalogID: model.id)
                }.value
                await refreshModelLibrary(verified: installed?.modelURL ?? configuration.customModelURL)
            } catch {
                if !Task.isCancelled { self.error = error.localizedDescription }
            }
        }
    }

    /// Keep just the most recent update while the UI is busy. A retry gets a fresh stream.
    private func download(_ model: DownloadableSegmentationModel) async throws -> DownloadedSegmentationModel {
        let (updates, reporter) = AsyncStream<Double>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let observer = Task {
            for await fraction in updates {
                guard !Task.isCancelled else { return }
                if Int(fraction * 100) > Int(downloadProgress * 100) { downloadProgress = fraction }
            }
        }
        defer { reporter.finish(); observer.cancel() }
        return try await DownloadedSegmentationModel(model) { reporter.yield($0) }
    }

    func cancelDownload() {
        guard !isImporting else { return }
        downloadTask?.cancel()
    }

    func reportImportError(_ error: Error) {
        let failure = error as NSError
        guard failure.domain != NSCocoaErrorDomain || failure.code != NSUserCancelledError else { return }
        self.error = error.localizedDescription
    }
}
