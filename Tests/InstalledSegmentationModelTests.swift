import Foundation
import Testing
@testable import BetterCamCore

struct InstalledSegmentationModelTests {
    @Test func importedModelsRemainSelectableAfterReloadWithoutOriginalFiles() throws {
        let store = try temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let fixture = try CustomModelFixture.make()
        defer { fixture.remove() }
        let first = try store.importModel(from: fixture.source, displayName: "Kompakt", catalogID: "compact")
        let second = try store.importModel(from: fixture.compiled, displayName: "Details", catalogID: "detail")
        fixture.remove()

        let reloaded = try SegmentationModelStore(root: store.directory)
        let installed = try reloaded.installedModels()
        #expect(installed.count == 2)
        let compact = try #require(installed.first { $0.catalogID == "compact" })
        #expect(compact.name == "Kompakt")
        #expect(compact.currentCatalogID == nil)
        #expect(compact.modelURL == first.customModelURL)
        #expect(try reloaded.load() == second)
        let selected = try reloaded.select(compact)
        #expect(selected.provider == .custom)
        #expect(selected.customModelURL == first.customModelURL)
        #expect(selected.customModelName == "Kompakt")
        #expect(try reloaded.load() == selected)
        try CustomForegroundSegmenter.validate(modelURL: compact.modelURL)
    }

    @Test func legacyActiveModelAppearsWithoutSidecarAndDoesNotDuplicateRegisteredModels() throws {
        let store = try temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let fixture = try CustomModelFixture.make()
        defer { fixture.remove() }
        let imported = try store.importModel(from: fixture.source)
        let modelURL = try #require(imported.customModelURL)
        let sidecar = modelURL.deletingPathExtension().appendingPathExtension("json")
        #expect(try store.installedModels().count == 1)
        try FileManager.default.removeItem(at: sidecar)

        var apple = imported
        apple.provider = .apple
        try store.save(apple)
        let installed = try store.installedModels()
        #expect(installed.count == 1)
        #expect(installed.first?.catalogID == nil)
        #expect(installed.first?.modelURL == modelURL)
        #expect(installed.first?.name == imported.customModelName)

        _ = try store.importModel(from: fixture.source, displayName: "Neu")
        #expect(try store.installedModels().contains { $0.modelURL == modelURL })
        #expect(try store.installedModels().count == 2)
    }

    @Test func staleAndExternalEntriesCannotBeSelectedOrListed() throws {
        let store = try temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        try store.save(SegmentationConfiguration())
        let models = store.directory.appendingPathComponent("Models")
        try FileManager.default.createDirectory(at: models, withIntermediateDirectories: true)
        let id = UUID().uuidString
        let external = InstalledSegmentationModel(id: id, catalogID: "invalid", name: "Outside",
            modelURL: store.directory.appendingPathComponent("\(id).mlmodelc"))
        try FileManager.default.createDirectory(at: external.modelURL, withIntermediateDirectories: true)
        try JSONEncoder().encode(external).write(to: models.appendingPathComponent("\(id).json"))
        #expect(throws: SegmentationModelStoreError.self) { try store.select(external) }

        let staleID = UUID().uuidString
        let stale = InstalledSegmentationModel(id: staleID, catalogID: nil, name: "Missing",
            modelURL: models.appendingPathComponent("\(staleID).mlmodelc"))
        try JSONEncoder().encode(stale).write(to: models.appendingPathComponent("\(staleID).json"))
        #expect(throws: SegmentationModelStoreError.self) { try store.select(stale) }
        #expect(try store.installedModels().isEmpty)
        #expect(try store.load().provider == .apple)
    }

    @Test(arguments: [false, true])
    func replacingAMissingSelectionPreservesOtherProfiles(importNew: Bool) throws {
        let store = try temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let fixture = try CustomModelFixture.make()
        defer { fixture.remove() }
        var first = try store.importModel(from: fixture.source)
        first.appleSettings.analysisWidth = 1024
        first.appleAccessories.enabled = false
        first.maskSettings = .cleanEdges
        first.inferenceSettings.computeUnits = .cpuOnly
        try store.save(first)
        let installed = try #require(try store.installedModels().first)
        let missing = try store.importModel(from: fixture.source)
        try FileManager.default.removeItem(at: #require(missing.customModelURL))
        #expect(throws: SegmentationModelStoreError.self) { try store.load() }
        let editable = try store.loadForEditing()
        #expect(editable.warning != nil)
        #expect(editable.configuration.provider == .apple)
        #expect(editable.configuration.customModelURL == nil)
        #expect(editable.configuration.customModelName == nil)
        #expect(editable.configuration.maskProfiles == missing.maskProfiles)
        #expect(editable.configuration.inferenceProfiles == missing.inferenceProfiles)
        #expect(throws: SegmentationModelStoreError.self) { try store.load() }

        if importNew { _ = try store.importModel(from: fixture.source) }
        let restored = try store.select(installed)
        #expect(restored.appleSettings == first.appleSettings)
        #expect(restored.appleAccessories == first.appleAccessories)
        #expect(restored.maskSettings == first.maskSettings)
        #expect(restored.inferenceSettings == first.inferenceSettings)
    }

    @Test func compiledModelMayNotRetainReferencesOutsideTheLibrary() throws {
        let store = try temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let fixture = try CustomModelFixture.make()
        defer { fixture.remove() }
        let active = try store.importModel(from: fixture.source)
        let nested = fixture.compiled.appendingPathComponent("Links")
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: nested.appendingPathComponent("source"),
                                                  withDestinationURL: fixture.source)
        #expect(throws: SegmentationModelStoreError.self) { try store.importModel(from: fixture.compiled) }
        #expect(try store.installedModels().count == 1)
        #expect(try store.load() == active)
        #expect(FileManager.default.fileExists(atPath: fixture.source.path))
    }

    @Test func symlinkCannotMasqueradeAsAnotherStoredModel() throws {
        let store = try temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let fixture = try CustomModelFixture.make()
        defer { fixture.remove() }
        let active = try store.importModel(from: fixture.source)
        let target = try #require(active.customModelURL)
        let id = UUID().uuidString
        let alias = target.deletingLastPathComponent().appendingPathComponent("\(id).mlmodelc")
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: target)
        let linked = InstalledSegmentationModel(id: id, catalogID: "u2netp", name: "Alias", modelURL: alias)
        try JSONEncoder().encode(linked).write(to: alias.deletingPathExtension().appendingPathExtension("json"))

        #expect(throws: SegmentationModelStoreError.self) { try store.select(linked) }
        #expect(throws: SegmentationModelStoreError.self) { try store.importModel(from: alias) }
        #expect(try store.installedModels().count == 1)
        #expect(try store.load() == active)
    }

    @Test func symlinkedLibraryDirectoryIsNeverUsedForImports() throws {
        let store = try temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let fixture = try CustomModelFixture.make()
        defer { fixture.remove() }
        let outside = fixture.directory.appendingPathComponent("Outside")
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        try store.save(SegmentationConfiguration())
        try FileManager.default.createSymbolicLink(at: store.directory.appendingPathComponent("Models"),
                                                  withDestinationURL: outside)
        #expect(throws: SegmentationModelStoreError.self) { try store.importModel(from: fixture.compiled) }
        #expect(throws: SegmentationModelStoreError.self) { try store.installedModels() }
        #expect(try FileManager.default.contentsOfDirectory(atPath: outside.path).isEmpty)
        #expect(try store.load().provider == .apple)
    }

    @Test func failedImportDoesNotAddLibraryEntryOrChangeSelection() throws {
        let store = try temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let fixture = try CustomModelFixture.make()
        defer { fixture.remove() }
        let selected = try store.importModel(from: fixture.source, displayName: "Aktiv", catalogID: "active")
        let before = try store.installedModels()
        let source = store.directory.appendingPathComponent("broken.mlmodelc")
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        #expect(throws: (any Error).self) {
            try store.importModel(from: source, displayName: "Defekt", catalogID: "broken")
        }
        #expect(try store.installedModels() == before)
        #expect(try store.load() == selected)
    }

    @Test(arguments: [false, true])
    func damagedInstalledModelCannotReplaceWorkingSelection(externalLink: Bool) throws {
        let store = try temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let fixture = try CustomModelFixture.make()
        defer { fixture.remove() }
        _ = try store.importModel(from: fixture.source, displayName: "Alt")
        let old = try #require(try store.installedModels().first)
        let active = try store.importModel(from: fixture.source, displayName: "Aktiv")

        if externalLink {
            try FileManager.default.createSymbolicLink(at: old.modelURL.appendingPathComponent("source"),
                                                      withDestinationURL: fixture.source)
        } else {
            try FileManager.default.removeItem(at: old.modelURL)
            try FileManager.default.createDirectory(at: old.modelURL, withIntermediateDirectories: false)
        }
        #expect(throws: (any Error).self) { try store.select(old) }
        #expect(try store.load() == active)
    }

    @Test func failedSelectionCommitRollsBackCompiledCopyAndSidecar() throws {
        let store = try temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let fixture = try CustomModelFixture.make()
        defer { fixture.remove() }
        try FileManager.default.createDirectory(at: store.directory.appendingPathComponent("configuration.json"),
                                                withIntermediateDirectories: true)
        #expect(throws: (any Error).self) {
            try store.importModel(from: fixture.source, displayName: "Rollback", catalogID: "rollback")
        }
        let files = try FileManager.default.contentsOfDirectory(atPath: store.directory.appendingPathComponent("Models").path)
        #expect(files.isEmpty)
    }

    private func temporaryStore() throws -> SegmentationModelStore {
        try SegmentationModelStore(root: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    }
}
