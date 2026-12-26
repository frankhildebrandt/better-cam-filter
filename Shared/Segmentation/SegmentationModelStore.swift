import CoreML
import Foundation

enum SegmentationModelStoreError: LocalizedError {
    case unsupportedFile
    case invalidModelLocation
    case missingCustomModel
    case externalReference

    var errorDescription: String? {
        switch self {
        case .unsupportedFile: "Bitte ein Core-ML-Modell als .mlmodel, .mlpackage oder .mlmodelc auswählen."
        case .invalidModelLocation: "Die gespeicherte Modelldatei gehört nicht zur BetterCam-Modellbibliothek. Bitte erneut importieren."
        case .missingCustomModel: "Bitte zuerst ein Custom-Modell importieren. Die gespeicherte Modelldatei ist nicht verfügbar."
        case .externalReference: "Die Modellkopie verweist auf Dateien außerhalb des Modells. Bitte ein vollständiges Core-ML-Modell importieren."
        }
    }
}

/// A failure accessing preferences does not mean the model package is damaged.
enum SegmentationPreferencesError: LocalizedError {
    case read(any Error)
    case write(any Error)

    var errorDescription: String? {
        switch self {
        case .read(let error): "Die Modelleinstellungen konnten nicht gelesen werden. \(error.localizedDescription)"
        case .write(let error): "Die Modelleinstellungen konnten nicht gespeichert werden. \(error.localizedDescription)"
        }
    }
}

struct SegmentationModelStore: Sendable {
    let directory: URL
    private let legacyAppleAccessories: AppleAccessorySelection
    private let validatePrediction: @Sendable (URL, ModelInferenceSettings) throws -> Void

    var models: URL { directory.appendingPathComponent("Models", isDirectory: true) }
    private var manifest: URL { directory.appendingPathComponent("configuration.json") }

    init(root: URL? = nil, legacyAppleAccessories: AppleAccessorySelection = .init(),
         validatePrediction: @escaping @Sendable (URL, ModelInferenceSettings) throws -> Void = CustomForegroundSegmenter.validate) throws {
        self.legacyAppleAccessories = legacyAppleAccessories
        self.validatePrediction = validatePrediction
        if let root {
            directory = root.standardizedFileURL
        } else {
            directory = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                    appropriateFor: nil, create: true)
                .appendingPathComponent("BetterCam/Segmentation", isDirectory: true)
        }
    }

    func load() throws -> SegmentationConfiguration {
        let (configuration, warning) = try loadForEditing()
        if let warning { throw warning }
        return configuration
    }

    private func readConfiguration() throws -> SegmentationConfiguration {
        guard !isLink(directory), !isLink(manifest) else { throw SegmentationModelStoreError.invalidModelLocation }
        guard FileManager.default.fileExists(atPath: manifest.path) else {
            return SegmentationConfiguration(appleAccessories: legacyAppleAccessories)
        }
        let decoder = JSONDecoder()
        decoder.userInfo[.legacyAppleAccessories] = legacyAppleAccessories
        return try decoder.decode(SegmentationConfiguration.self, from: Data(contentsOf: manifest))
    }

    /// Keep unrelated settings available for repair, without changing the saved selection.
    func loadForEditing() throws -> (configuration: SegmentationConfiguration, warning: SegmentationModelStoreError?) {
        try editable(readConfiguration())
    }

    private func editable(_ stored: SegmentationConfiguration) throws
        -> (configuration: SegmentationConfiguration, warning: SegmentationModelStoreError?) {
        var configuration = stored
        do {
            try check(configuration)
            return (configuration, nil)
        } catch let warning as SegmentationModelStoreError {
            if configuration.provider == .custom { configuration.provider = .apple }
            configuration.customModelURL = nil
            configuration.customModelName = nil
            return (configuration, warning)
        }
    }

    func save(_ configuration: SegmentationConfiguration) throws {
        try check(configuration)
        do { try persist(configuration) }
        catch { throw SegmentationPreferencesError.write(error) }
    }

    private func persist(_ configuration: SegmentationConfiguration) throws {
        // A missing pre-library copy may only be referenced by the previous manifest. Preserve its
        // identity on the first write after fallback, so the owner can still repair it later.
        if let previous = try? readConfiguration(), previous.customModelURL != configuration.customModelURL,
           let legacy = legacyModel(in: previous) {
            let sidecar = models.appendingPathComponent("\(legacy.id).json")
            if !isLink(sidecar), !FileManager.default.fileExists(atPath: sidecar.path) {
                try FileManager.default.createDirectory(at: models, withIntermediateDirectories: true)
                try JSONEncoder().encode(legacy).write(to: sidecar, options: .atomic)
            }
        }
        try writeConfiguration(configuration)
    }

    /// Removing another entry must not commit an automatic fallback for a temporarily missing selection.
    func removeProfile(for model: InstalledSegmentationModel) throws -> SegmentationConfiguration {
        var stored = try readConfiguration()
        let profile = model.modelURL.lastPathComponent
        if stored.customModelURL?.lastPathComponent == profile {
            if stored.provider == .custom { stored.provider = .apple }
            stored.customModelURL = nil
            stored.customModelName = nil
        }
        stored.maskProfiles.removeValue(forKey: profile)
        stored.inferenceProfiles.removeValue(forKey: profile)
        let result = try editable(stored).configuration
        try writeConfiguration(stored)
        return result
    }

    private func writeConfiguration(_ configuration: SegmentationConfiguration) throws {
        guard !isLink(directory), !isLink(manifest) else { throw SegmentationModelStoreError.invalidModelLocation }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(configuration).write(to: manifest, options: .atomic)
    }

    /// The picker offers only present packages. Management also needs missing ones for repair.
    func installedModels() throws -> [InstalledSegmentationModel] {
        try registeredModels().filter(isInstalled)
    }

    func isInstalled(_ model: InstalledSegmentationModel) -> Bool {
        (try? check(model)) != nil
    }

    func registeredModels() throws -> [InstalledSegmentationModel] {
        try checkLibraryLocation()
        var installed = [String: InstalledSegmentationModel]()
        if FileManager.default.fileExists(atPath: models.path) {
            let files = try FileManager.default.contentsOfDirectory(at: models, includingPropertiesForKeys: [.isRegularFileKey])
            for file in files where file.pathExtension == "json" {
                guard !isLink(file), (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true,
                      let data = try? Data(contentsOf: file),
                      let model = try? JSONDecoder().decode(InstalledSegmentationModel.self, from: data),
                      model.id == file.deletingPathExtension().lastPathComponent,
                      (try? check(model, requirePackage: false)) != nil else { continue }
                installed[model.id] = model
            }
        }
        if let current = try? readConfiguration(), let legacy = legacyModel(in: current), installed[legacy.id] == nil {
            installed[legacy.id] = legacy
        }
        return installed.values.sorted {
            $0.name == $1.name ? $0.id < $1.id : $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    /// An installed model might have been damaged or replaced since its import.
    func select(_ model: InstalledSegmentationModel) throws -> SegmentationConfiguration {
        try commitSelection(model)
    }

    func validate(_ model: InstalledSegmentationModel, settings: ModelInferenceSettings? = nil) throws {
        try check(model)
        if try inspectPackage(at: model.modelURL).hasExternalLinks {
            throw SegmentationModelStoreError.externalReference
        }
        let inference: ModelInferenceSettings
        do {
            inference = try settings ?? readConfiguration().inferenceProfiles[model.modelURL.lastPathComponent] ?? .init()
        } catch { throw SegmentationPreferencesError.read(error) }
        try validatePrediction(model.modelURL, inference)
    }

    private func commitSelection(_ model: InstalledSegmentationModel, newSidecar: URL? = nil) throws -> SegmentationConfiguration {
        var configuration: SegmentationConfiguration
        do { configuration = try loadForEditing().configuration }
        catch is DecodingError { configuration = SegmentationConfiguration(appleAccessories: legacyAppleAccessories) }
        catch { throw SegmentationPreferencesError.read(error) }
        configuration.provider = .custom
        configuration.customModelURL = model.modelURL
        configuration.customModelName = model.name
        if !configuration.hasMaskSettings { configuration.maskSettings = SegmentationModelCatalog.defaultMaskSettings(for: model.catalogID) }
        try validate(model, settings: configuration.inferenceSettings)
        if let newSidecar { try JSONEncoder().encode(model).write(to: newSidecar, options: .atomic) }
        try save(configuration)
        return configuration
    }

    private func legacyModel(in configuration: SegmentationConfiguration) -> InstalledSegmentationModel? {
        guard let url = configuration.customModelURL else { return nil }
        let legacy = InstalledSegmentationModel(id: url.deletingPathExtension().lastPathComponent, catalogID: nil,
            name: configuration.customModelName ?? "Custom-Modell", modelURL: url)
        return (try? check(legacy, requirePackage: false)) != nil ? legacy : nil
    }

    /// Commit a new selection only after an owned copy compiles, validates and persists successfully.
    func importModel(from url: URL, displayName: String? = nil, catalogID: String? = nil) throws -> SegmentationConfiguration {
        try checkLibraryLocation()
        let id = UUID().uuidString
        let destination = models.appendingPathComponent(id).appendingPathExtension("mlmodelc")
        let sidecar = models.appendingPathComponent(id).appendingPathExtension("json")
        var committed = false
        defer {
            if !committed {
                try? FileManager.default.removeItem(at: destination)
                try? FileManager.default.removeItem(at: sidecar)
            }
        }
        try copyModel(from: url, to: destination)
        let name = displayName ?? url.deletingPathExtension().lastPathComponent
        let installed = InstalledSegmentationModel(id: id, catalogID: catalogID, name: name, modelURL: destination)
        let configuration = try commitSelection(installed, newSidecar: sidecar)
        committed = true
        return configuration
    }

    func copyModel(from url: URL, to destination: URL) throws {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let format = url.pathExtension.lowercased()
        guard ["mlmodel", "mlpackage", "mlmodelc"].contains(format) else {
            throw SegmentationModelStoreError.unsupportedFile
        }
        let compiled: URL
        if format == "mlmodelc" { compiled = url }
        else { compiled = try MLModel.compileModel(at: url) }
        defer { if format != "mlmodelc" { try? FileManager.default.removeItem(at: compiled) } }
        try checkLibraryLocation()
        try FileManager.default.createDirectory(at: models, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: compiled, to: destination)
    }

    func isLink(_ url: URL) -> Bool {
        (try? FileManager.default.destinationOfSymbolicLink(atPath: url.path)) != nil
    }

    private func checkLibraryLocation() throws {
        if isLink(models) || isLink(directory) {
            throw SegmentationModelStoreError.invalidModelLocation
        }
    }

    /// A copied .mlmodelc must still work when the source's security-scoped access ends.
    func inspectPackage(at model: URL) throws -> (byteCount: Int64, hasExternalLinks: Bool) {
        var size: Int64 = 0
        var hasExternalLinks = false
        let prefix = model.resolvingSymlinksInPath().path + "/"
        let keys: Set<URLResourceKey> = [.isSymbolicLinkKey, .isDirectoryKey, .isRegularFileKey, .fileSizeKey]
        func inspect(_ directory: URL) throws {
            for file in try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys)) {
                let values = try file.resourceValues(forKeys: keys)
                if values.isSymbolicLink == true {
                    if !file.resolvingSymlinksInPath().path.hasPrefix(prefix) { hasExternalLinks = true }
                } else if values.isDirectory == true {
                    try inspect(file)
                } else if values.isRegularFile == true, let count = values.fileSize {
                    size += Int64(count)
                }
            }
        }
        try inspect(model)
        return (size, hasExternalLinks)
    }

    private func check(_ model: InstalledSegmentationModel, requirePackage: Bool = true) throws {
        guard model.id == model.modelURL.deletingPathExtension().lastPathComponent else {
            throw SegmentationModelStoreError.invalidModelLocation
        }
        try check(SegmentationConfiguration(provider: requirePackage ? .custom : .apple, customModelURL: model.modelURL))
    }

    private func check(_ configuration: SegmentationConfiguration) throws {
        if let url = configuration.customModelURL {
            try checkLibraryLocation()
            let resolved = url.resolvingSymlinksInPath().standardizedFileURL
            guard url.isFileURL, url.pathExtension == "mlmodelc", !isLink(url),
                  url.deletingLastPathComponent().standardizedFileURL == models.standardizedFileURL,
                  UUID(uuidString: url.deletingPathExtension().lastPathComponent) != nil,
                  resolved.lastPathComponent == url.lastPathComponent,
                  resolved.deletingLastPathComponent().path == models.resolvingSymlinksInPath().standardizedFileURL.path else {
                throw SegmentationModelStoreError.invalidModelLocation
            }
        }
        if configuration.provider == .custom {
            guard let url = configuration.customModelURL,
                  (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else {
                throw SegmentationModelStoreError.missingCustomModel
            }
        }
    }
}
