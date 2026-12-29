import CryptoKit
import Foundation
import Testing
@testable import BetterCamCore

struct SegmentationModelManagementTests {
    private let files = FileManager.default

    private func temporaryStore() throws -> SegmentationModelStore {
        try SegmentationModelStore(root: files.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    }

    @Test func predictionsUseTheSelectedModelsProfileOrTheExplicitSceneSnapshot() throws {
        let store = try temporaryStore()
        defer { try? files.removeItem(at: store.directory) }
        let fixture = try CustomModelFixture.make()
        defer { fixture.remove() }
        var saved = try store.importModel(from: fixture.compiled)
        let model = try #require(try store.installedModels().first)
        saved.inferenceSettings = .init(computeUnits: .cpuOnly, inputScaling: .aspectFit)
        var scene = saved
        scene.inferenceSettings = .init(computeUnits: .cpuAndGPU, inputScaling: .aspectFill)
        var apple = saved
        apple.provider = .apple
        try store.save(apple)

        // Fail at the prediction boundary so a silently skipped check cannot pass the test.
        struct PredictionFailure: Error, Equatable { let settings: ModelInferenceSettings }
        let checking = try SegmentationModelStore(root: store.directory) { _, settings in
            throw PredictionFailure(settings: settings)
        }
        let expected = PredictionFailure(settings: saved.inferenceSettings)
        let revision = try ModelPackageRevision(model)
        #expect(throws: expected) { try checking.validate(model) }
        #expect(throws: expected) { try checking.select(model) }
        #expect(throws: expected) { try checking.repair(model, from: fixture.compiled) }
        #expect(throws: PredictionFailure(settings: scene.inferenceSettings)) { try checking.prepareScene(scene) }
        #expect(try ModelPackageRevision(model) == revision)
        #expect(try store.load() == apple)
        #expect(try files.contentsOfDirectory(atPath: store.models.path).count == 2)
    }

    @Test func repairRejectsAProfileChangedDuringPrediction() throws {
        let store = try temporaryStore()
        defer { try? files.removeItem(at: store.directory) }
        let fixture = try CustomModelFixture.make()
        defer { fixture.remove() }
        var apple = try store.importModel(from: fixture.compiled)
        let model = try #require(try store.installedModels().first)
        apple.provider = .apple
        try store.save(apple)
        let revision = try ModelPackageRevision(model)
        let checking = try SegmentationModelStore(root: store.directory) { url, settings in
            try CustomForegroundSegmenter.validate(modelURL: url, settings: settings)
            var changed = try store.load()
            changed.inferenceProfiles[model.modelURL.lastPathComponent] = .init(computeUnits: .cpuOnly)
            try store.save(changed)
        }
        #expect(throws: SegmentationManagementError.self) { try checking.repair(model, from: fixture.compiled) }
        #expect(try ModelPackageRevision(model) == revision)
        #expect(try store.load().inferenceProfiles[model.modelURL.lastPathComponent]?.computeUnits == .cpuOnly)
        #expect(try files.contentsOfDirectory(atPath: store.models.path).count == 2)
    }

    @Test func inventoryIncludesNestedStorageAndUnavailablePackagesWithoutActivatingThem() throws {
        let store = try temporaryStore()
        defer { try? files.removeItem(at: store.directory) }
        let fixture = try CustomModelFixture.make()
        defer { fixture.remove() }
        _ = try store.importModel(from: fixture.source)
        let model = try #require(try store.installedModels().first)
        let selected = try store.importModel(from: fixture.source, displayName: "Aktiv")
        let bytes = try #require(try store.managedModels().first { $0.id == model.id }?.byteCount)
        #expect(bytes > 0)

        let nested = model.modelURL.appendingPathComponent("Nested")
        try files.createDirectory(at: nested, withIntermediateDirectories: false)
        try Data(repeating: 3, count: 132).write(to: nested.appendingPathComponent("Weights"))
        #expect(try store.managedModels().first { $0.id == model.id }?.byteCount == bytes + 132)
        try files.createSymbolicLink(at: nested.appendingPathComponent("External"), withDestinationURL: fixture.source)
        let damaged = try #require(try store.managedModels().first { $0.id == model.id })
        #expect(damaged.byteCount == bytes + 132)
        #expect(damaged.status == .damaged(SegmentationModelStoreError.externalReference.localizedDescription))
        try files.removeItem(at: model.modelURL)
        #expect(try store.installedModels().count == 1)
        #expect(try store.managedModels().first { $0.id == model.id }?.status == .missing)
        try files.createDirectory(at: model.modelURL, withIntermediateDirectories: false)
        let entry = try #require(try store.managedModels().first { $0.id == model.id })
        guard case .damaged = entry.status else { Issue.record("Empty model was reported usable"); return }
        #expect(throws: (any Error).self) { try store.validate(model) }
        #expect(try store.load() == selected)
    }

    @Test(arguments: [false, true])
    func repairPreservesIDProfileAndSelectionEvenWithoutAnExistingPackage(missing: Bool) throws {
        let store = try temporaryStore()
        defer { try? files.removeItem(at: store.directory) }
        let fixture = try CustomModelFixture.make()
        defer { fixture.remove() }
        var original = try store.importModel(from: fixture.compiled, displayName: "Eigene Maske")
        original.maskSettings = .cleanEdges
        original.inferenceSettings.computeUnits = .cpuOnly
        try store.save(original)
        let model = try #require(try store.installedModels().first)
        let active = try store.importModel(from: fixture.source, displayName: "Aktiv")
        try files.removeItem(at: model.modelURL)
        if !missing { try files.createDirectory(at: model.modelURL, withIntermediateDirectories: false) }
        try store.repair(model, from: fixture.source)
        #expect(try store.load() == active)
        #expect(try store.installedModels().contains(model))
        #expect(try files.contentsOfDirectory(atPath: store.models.path).count == 4)
        let restored = try store.select(model)
        #expect(restored.customModelName == original.customModelName)
        #expect(restored.customModelURL == original.customModelURL)
        #expect(restored.maskSettings == original.maskSettings)
        #expect(restored.inferenceSettings == original.inferenceSettings)
    }

    @Test func failedRepairLeavesCompiledPackageProfilesAndMetadataUntouched() throws {
        let store = try temporaryStore()
        defer { try? files.removeItem(at: store.directory) }
        let fixture = try CustomModelFixture.make()
        defer { fixture.remove() }
        let invalid = try CustomModelFixture.make(unsupported: .colorOutput)
        defer { invalid.remove() }
        var apple = try store.importModel(from: fixture.source)
        apple.provider = .apple
        try store.save(apple)
        let model = try #require(try store.installedModels().first)
        let before = try files.contentsOfDirectory(atPath: store.models.path).sorted()
        let prepared = try store.prepareScene(SegmentationConfiguration(provider: .custom, customModelURL: model.modelURL))
        #expect(throws: (any Error).self) { try store.repair(model, from: invalid.compiled) }
        #expect(try files.contentsOfDirectory(atPath: store.models.path).sorted() == before)
        #expect(try store.load() == apple)
        #expect(try store.installedModels() == [model])
        try store.validate(model)
        // The preflight would now be stale even for a byte-for-byte identical replacement.
        #expect(try store.applyScene(prepared, preserving: apple).customModelURL == model.modelURL)
    }

    @Test func catalogRepairRequiresMatchingVerifiedDownload() async throws {
        let store = try temporaryStore()
        defer { try? files.removeItem(at: store.directory) }
        let fixture = try CustomModelFixture.make()
        defer { fixture.remove() }
        let bytes = try Data(contentsOf: fixture.source)
        let url = URL(string: "https://models.example/fixture.mlmodel")!
        let catalog = DownloadableSegmentationModel(id: "fixture", title: "Test", summary: "", downloadURL: url,
            sourceURL: url, license: "", byteCount: Int64(bytes.count),
            sha256: SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined(), fileName: "Fixture.mlmodel")
        var apple = try store.importModel(from: fixture.compiled, catalogID: catalog.id)
        apple.provider = .apple
        try store.save(apple)
        let model = try #require(try store.installedModels().first)
        try files.removeItem(at: model.modelURL)
        #expect(throws: SegmentationManagementError.self) { try store.repair(model, from: fixture.source) }

        let staging = store.directory.appendingPathComponent("Downloads")
        for corrupt in [true, false] {
            let downloader = SegmentationModelDownloader(temporaryRoot: staging) { source, destination, progress in
                var copy = bytes
                if corrupt { copy[0] ^= 1 }
                try copy.write(to: destination)
                try progress(Int64(copy.count))
                return HTTPURLResponse(url: source, statusCode: 200, httpVersion: nil, headerFields: nil)!
            }
            if corrupt {
                await #expect(throws: SegmentationDownloadError.self) {
                    try await DownloadedSegmentationModel(catalog, using: downloader) { _ in }
                }
                #expect(try store.managedModels().first?.status == .missing)
            } else {
                let download = try await DownloadedSegmentationModel(catalog, using: downloader) { _ in }
                defer { download.remove() }
                try store.repair(model, using: download)
                try store.validate(model)
                #expect(try store.installedModels() == [model])
            }
            #expect(try store.load() == apple)
        }
        #expect(try files.contentsOfDirectory(atPath: staging.path).isEmpty)
    }

    @Test func deletingAnInactiveModelOnlyRemovesItsOwnPackageAndProfiles() throws {
        let store = try temporaryStore()
        defer { try? files.removeItem(at: store.directory) }
        let fixture = try CustomModelFixture.make()
        defer { fixture.remove() }
        var first = try store.importModel(from: fixture.source)
        first.inferenceSettings.computeUnits = .cpuOnly
        try store.save(first)
        let model = try #require(try store.installedModels().first)
        #expect(throws: SegmentationManagementError.self) { try store.delete(model) }
        #expect(throws: SegmentationManagementError.self) { try store.repair(model, from: fixture.source) }
        #expect(try store.load() == first)
        var active = try store.importModel(from: fixture.compiled)
        active.inferenceSettings.computeUnits = .cpuAndGPU
        try store.save(active)
        let deleted = try store.delete(model)
        active.maskProfiles.removeValue(forKey: model.modelURL.lastPathComponent)
        active.inferenceProfiles.removeValue(forKey: model.modelURL.lastPathComponent)
        #expect(deleted == active)
        #expect(try store.load() == active)
        #expect(!files.fileExists(atPath: model.modelURL.path))
        #expect(files.fileExists(atPath: fixture.source.path))
        #expect(try files.contentsOfDirectory(atPath: store.models.path).count == 2)
        #expect(throws: SegmentationManagementError.self) { try store.delete(model) }
    }

    @Test func legacyModelCanBeRepairedAfterLossAndDeletedAfterSwitchingToApple() throws {
        let store = try temporaryStore()
        defer { try? files.removeItem(at: store.directory) }
        let fixture = try CustomModelFixture.make()
        defer { fixture.remove() }
        let active = try store.importModel(from: fixture.source)
        let model = try #require(try store.installedModels().first)
        try files.removeItem(at: model.modelURL.deletingPathExtension().appendingPathExtension("json"))
        try files.removeItem(at: model.modelURL)
        #expect(try store.loadForEditing().configuration.provider == .apple)
        #expect(try store.managedModels().first?.status == .missing)
        try store.repair(model, from: fixture.source)
        #expect(try store.load() == active)
        var apple = active
        apple.provider = .apple
        try store.save(apple)
        let deleted = try store.delete(model)
        #expect(deleted.provider == .apple)
        #expect(deleted.customModelURL == nil)
        #expect(deleted.customModelName == nil)
        #expect(try store.managedModels().isEmpty)
    }

    @Test func writingSettingsAfterFallbackDoesNotForgetMissingLegacyModel() throws {
        let store = try temporaryStore()
        defer { try? files.removeItem(at: store.directory) }
        let fixture = try CustomModelFixture.make()
        defer { fixture.remove() }
        _ = try store.importModel(from: fixture.source)
        let model = try #require(try store.installedModels().first)
        try files.removeItem(at: store.models)
        var fallback = try store.loadForEditing().configuration
        fallback.appleSettings.quality = .fast
        try store.save(fallback)
        #expect(try store.managedModels().first?.model == model)
        try store.repair(model, from: fixture.source)
        #expect(try store.load() == fallback)
        #expect(try store.installedModels() == [model])
    }

    @Test func deletingAMissingLegacySelectionNeedsNoModelsDirectoryAndPreservesOtherSettings() throws {
        let store = try temporaryStore()
        defer { try? files.removeItem(at: store.directory) }
        let fixture = try CustomModelFixture.make()
        defer { fixture.remove() }
        var selected = try store.importModel(from: fixture.compiled)
        let model = try #require(try store.installedModels().first)
        selected.inferenceSettings = .init(computeUnits: .cpuOnly, inputScaling: .aspectFill)
        selected.appleAccessories.enabled = false
        selected.appleSettings.quality = .fast
        selected.maskProfiles["apple"] = .detailed
        let other = "\(UUID().uuidString).mlmodelc"
        selected.maskProfiles[other] = .cleanEdges
        selected.inferenceProfiles[other] = .init(inputScaling: .aspectFit)
        try store.save(selected)
        try files.removeItem(at: store.models)
        #expect(try store.managedModels().first?.status == .missing)

        var expected = selected
        expected.provider = .apple
        expected.customModelName = nil
        expected.customModelURL = nil
        expected.maskProfiles.removeValue(forKey: model.modelURL.lastPathComponent)
        expected.inferenceProfiles.removeValue(forKey: model.modelURL.lastPathComponent)
        #expect(try store.delete(model) == expected)
        #expect(try store.load() == expected)
        #expect(try store.managedModels().isEmpty)
        #expect(!files.fileExists(atPath: store.models.path))
    }

    @Test func deletingAnUnrelatedModelRetainsAMissingSavedSelectionUntilRepair() throws {
        let store = try temporaryStore()
        defer { try? files.removeItem(at: store.directory) }
        let fixture = try CustomModelFixture.make()
        defer { fixture.remove() }
        _ = try store.importModel(from: fixture.source, displayName: "Entfernen")
        let first = try #require(try store.installedModels().first)
        let selected = try store.importModel(from: fixture.source, displayName: "Behalten")
        let missing = try #require(try store.installedModels().first { $0.id != first.id })
        try files.removeItem(at: missing.modelURL)
        #expect(try store.delete(first).provider == .apple)
        #expect(throws: SegmentationModelStoreError.self) { try store.load() }
        try store.repair(missing, from: fixture.source)
        #expect(try store.load().customModelURL == selected.customModelURL)
        #expect(try store.load().provider == .custom)
        #expect(try store.load().maskProfiles[first.modelURL.lastPathComponent] == nil)
    }

    @Test func forgedAndSymlinkedEntriesCannotRemoveOrReplaceOtherFiles() throws {
        let store = try temporaryStore()
        defer { try? files.removeItem(at: store.directory) }
        let fixture = try CustomModelFixture.make()
        defer { fixture.remove() }
        var apple = try store.importModel(from: fixture.source)
        apple.provider = .apple
        try store.save(apple)
        let model = try #require(try store.installedModels().first)
        let id = UUID().uuidString
        let fake = InstalledSegmentationModel(id: id, catalogID: nil, name: "Fremd",
            modelURL: store.models.appendingPathComponent("\(id).mlmodelc"))
        try files.copyItem(at: fixture.compiled, to: fake.modelURL)
        #expect(throws: SegmentationManagementError.self) { try store.delete(fake) }
        #expect(throws: SegmentationManagementError.self) { try store.repair(fake, from: fixture.source) }
        #expect(files.fileExists(atPath: fake.modelURL.path))

        let metadata = model.modelURL.deletingPathExtension().appendingPathExtension("json")
        try files.removeItem(at: metadata)
        try files.createSymbolicLink(at: metadata, withDestinationURL: fixture.source)
        #expect(throws: (any Error).self) { try store.delete(model) }
        #expect(throws: (any Error).self) { try store.repair(model, from: fixture.source) }
        #expect(files.fileExists(atPath: fixture.source.path))
        try files.removeItem(at: metadata)
        try files.removeItem(at: model.modelURL)
        try files.createSymbolicLink(at: model.modelURL, withDestinationURL: fixture.compiled)
        #expect(throws: (any Error).self) { try store.delete(model) }
        #expect(throws: (any Error).self) { try store.repair(model, from: fixture.source) }
        try CustomForegroundSegmenter.validate(modelURL: fixture.compiled)
    }

    @Test func preparedSceneResolvesLibraryIDAndMergesOnlyItsOwnProfileAtCommitTime() throws {
        let store = try temporaryStore()
        defer { try? files.removeItem(at: store.directory) }
        let fixture = try CustomModelFixture.make()
        defer { fixture.remove() }
        _ = try store.importModel(from: fixture.source, displayName: "Original")
        let model = try #require(try store.installedModels().first)
        var current = try store.importModel(from: fixture.source, displayName: "Zweites")
        var snapshot = SegmentationConfiguration(provider: .custom,
            customModelURL: URL(fileURLWithPath: "/" + model.modelURL.lastPathComponent), customModelName: "Fremder Name")
        snapshot.appleAccessories.enabled = false
        snapshot.appleSettings.quality = .fast
        snapshot.maskSettings = .cleanEdges
        snapshot.inferenceSettings.computeUnits = .cpuOnly
        let other = try #require(current.customModelURL?.lastPathComponent)
        snapshot.maskProfiles[other] = .original
        let prepared = try store.prepareScene(snapshot)
        current.maskSettings = .detailed
        current.inferenceSettings.computeUnits = .cpuAndGPU
        try store.save(current)
        let applied = try store.applyScene(prepared, preserving: current)
        #expect(try store.load() == applied)
        #expect(applied.customModelName == model.name)
        #expect(applied.customModelURL == model.modelURL)
        #expect(applied.maskSettings == snapshot.maskSettings)
        #expect(applied.inferenceSettings == snapshot.inferenceSettings)
        #expect(applied.appleSettings == snapshot.appleSettings)
        #expect(applied.appleAccessories == snapshot.appleAccessories)
        #expect(applied.maskProfiles[other] == current.maskSettings)
        #expect(applied.inferenceProfiles[other] == current.inferenceSettings)
    }

    @Test func sceneCannotActivateArbitraryModelPathsOrARepairedPackageWithoutRevalidation() throws {
        let store = try temporaryStore()
        defer { try? files.removeItem(at: store.directory) }
        let fixture = try CustomModelFixture.make()
        defer { fixture.remove() }
        let snapshot = try store.importModel(from: fixture.source)
        let model = try #require(try store.installedModels().first)
        var apple = snapshot
        apple.provider = .apple
        try store.save(apple)
        let external = SegmentationConfiguration(provider: .custom, customModelURL: fixture.compiled)
        #expect(throws: SegmentationManagementError.self) { try store.prepareScene(external) }
        let prepared = try store.prepareScene(snapshot)
        try store.repair(model, from: fixture.source)
        #expect(throws: SegmentationManagementError.self) { try store.applyScene(prepared, preserving: apple) }
        #expect(try store.load() == apple)
    }

    @Test func appleScenePreservesAllCustomProfilesAndNeverInstallsASceneURL() throws {
        let store = try temporaryStore()
        defer { try? files.removeItem(at: store.directory) }
        let fixture = try CustomModelFixture.make()
        defer { fixture.remove() }
        var current = try store.importModel(from: fixture.source)
        current.inferenceSettings.inputScaling = .aspectFit
        try store.save(current)
        let file = try #require(current.customModelURL?.lastPathComponent)
        var scene = SegmentationConfiguration(provider: .appleObjects, customModelURL: fixture.compiled)
        scene.maskSettings = .cleanEdges
        scene.inferenceSettings.computeUnits = .cpuOnly
        let applied = try store.applyScene(store.prepareScene(scene), preserving: current)
        #expect(applied.customModelURL == current.customModelURL)
        #expect(applied.maskProfiles[file] == current.maskSettings)
        #expect(applied.inferenceProfiles[file] == current.inferenceSettings)
        #expect(applied.maskSettings == scene.maskSettings)
        #expect(applied.inferenceSettings == scene.inferenceSettings)
        #expect(try store.load() == applied)
    }
}
