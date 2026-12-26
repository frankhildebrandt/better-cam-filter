import Combine
import Foundation

/// Exercise the published model library and scene guards using only a synthetic Core ML model.
@MainActor
enum VerifyModelManagement {
    static func run() async throws {
        let fixture = try CustomModelFixture.make()
        defer { fixture.remove() }
        let suite = "de.bettercam.models.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = try SegmentationModelStore(root: fixture.directory.appendingPathComponent("Library"))
        let initial = SegmentationSettingsModel(store: store, defaults: defaults)
        await initial.importModel(fixture.compiled)
        guard let model = initial.installedModels.first else { throw SegmentationManagementError.unknownModel }
        precondition(initial.isActive(model) && initial.managedModels.first?.status == .verified)
        initial.updateMaskSettings(.cleanEdges)
        initial.updateInferenceSettings(.init(computeUnits: .cpuOnly, inputScaling: .aspectFit))
        let selected = initial.configuration
        let invalid = fixture.directory.appendingPathComponent("unsupported.txt")
        await initial.delete(model)
        await initial.repairCustomModel(model, from: invalid)
        precondition(initial.error == nil && initial.configuration == selected)

        try FileManager.default.createSymbolicLink(at: model.modelURL.appendingPathComponent("External"),
                                                    withDestinationURL: fixture.source)
        await initial.verify(model)
        let reason = SegmentationModelStoreError.externalReference.localizedDescription
        precondition(initial.managedModels.first?.status == .damaged(reason) && initial.configuration == selected)

        // A missing active copy is editable after relaunch. Failed repair must keep the saved profiles.
        try FileManager.default.removeItem(at: model.modelURL)
        await initial.verify(model)
        precondition(initial.managedModels.first?.status == .missing && !initial.isBusy)
        precondition(initial.installedModels.isEmpty && initial.managedModels.first?.byteCount == 0)
        initial.select(model)
        for await checking in initial.$isImporting.values where !checking { break }
        precondition(initial.error?.contains(model.name) == true && initial.configuration == selected)
        precondition(initial.managedModels.first?.status == .missing)

        let settings = SegmentationSettingsModel(store: store, defaults: defaults)
        await settings.refreshModelLibrary()
        let fallback = settings.configuration
        precondition(settings.error != nil && fallback.provider == .apple && !settings.isActive(model))
        precondition(settings.installedModels.isEmpty && settings.managedModels.first?.status == .missing)
        await settings.repairCustomModel(model, from: invalid)
        precondition(settings.error?.contains(model.name) == true && !settings.isBusy)
        precondition(settings.configuration == fallback && settings.managedModels.first?.status == .missing)
        await settings.repairCustomModel(model, from: fixture.compiled)
        precondition(settings.error == nil && !settings.isBusy && settings.configuration == selected)
        precondition(settings.installedModels == [model] && settings.managedModels.first?.status == .verified)

        settings.select(.appleObjects)
        settings.updateMaskSettings(.detailed)
        let apple = settings.configuration
        try await checkPreferencesFailure(store: store, model: model, defaults: defaults, original: apple)
        try store.save(apple)
        let prepared = try await settings.prepareScene(selected)
        // Attempt a competing selection while verification publishes its result, without sleeps.
        var observedID: String?
        let observation = settings.$managedModels.dropFirst().prefix(1).sink { _ in
            observedID = settings.busyModelID
            settings.select(.apple)
        }
        await settings.verify(model)
        observation.cancel()
        precondition(observedID == model.id && !settings.isBusy && settings.configuration == apple)
        precondition(settings.managedModels.first?.status == .verified)

        settings.select(model)
        do {
            _ = try await settings.prepareScene(apple)
            preconditionFailure("Scene validation started during model selection")
        } catch SegmentationManagementError.busy {}
        do {
            try settings.applyScene(prepared)
            preconditionFailure("Scene applied during model selection")
        } catch SegmentationManagementError.busy {}
        for await checking in settings.$isImporting.values where !checking { break }
        precondition(settings.isActive(model) && settings.configuration.maskSettings == selected.maskSettings)
        precondition(settings.configuration.inferenceSettings == selected.inferenceSettings)

        settings.select(.appleObjects)
        await settings.delete(model)
        precondition(settings.error == nil && !settings.isBusy)
        precondition(settings.installedModels.isEmpty && settings.managedModels.isEmpty)
        do {
            try settings.applyScene(prepared)
            preconditionFailure("Scene reactivated a deleted model")
        } catch SegmentationManagementError.changedModel {}
        await settings.delete(model)
        precondition(settings.error?.contains(model.name) == true && !settings.isBusy)
        let persisted = try store.load()
        precondition(settings.configuration == persisted && persisted.provider == .appleObjects)
        precondition(persisted.maskSettings == apple.maskSettings && persisted.customModelURL == nil)
        precondition(persisted.maskProfiles[model.modelURL.lastPathComponent] == nil)
        precondition(persisted.inferenceProfiles[model.modelURL.lastPathComponent] == nil)
        print("Model management passed fallback, repair, selection, persistence retry, scene conflict and deletion checks.")
    }

    private static func checkPreferencesFailure(store: SegmentationModelStore, model: InstalledSegmentationModel,
                                                defaults: UserDefaults, original: SegmentationConfiguration) async throws {
        let files = FileManager.default
        let manifest = store.directory.appendingPathComponent("configuration.json")
        let backup = store.directory.appendingPathComponent("Original")
        let interrupted = try SegmentationModelStore(root: store.directory) { url, settings in
            try CustomForegroundSegmenter.validate(modelURL: url, settings: settings)
            // Block only the first commit, after the prediction succeeds, without relying on file permissions.
            let files = FileManager.default
            if !files.fileExists(atPath: backup.path) {
                try files.moveItem(at: manifest, to: backup)
                try files.createSymbolicLink(at: manifest, withDestinationURL: backup)
            }
        }
        let settings = SegmentationSettingsModel(store: interrupted, defaults: defaults)
        await settings.refreshModelLibrary()
        settings.select(model)
        for await checking in settings.$isImporting.values where !checking { break }
        precondition(settings.error?.contains("gespeichert") == true && settings.configuration == original)
        precondition(settings.managedModels.first?.status == .verified && settings.installedModels == [model])
        await settings.verify(model)
        precondition(settings.error?.contains("gelesen") == true && settings.configuration == original)
        precondition(settings.managedModels.first?.status == .verified && !settings.isBusy)

        try files.removeItem(at: manifest)
        try files.copyItem(at: backup, to: manifest)
        let restored = try store.load()
        precondition(restored == original)
        settings.select(model)
        for await checking in settings.$isImporting.values where !checking { break }
        precondition(settings.isActive(model) && settings.error == nil && !settings.isBusy)
    }
}
