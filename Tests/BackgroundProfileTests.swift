import Foundation
import Testing
@testable import BackgroundKit

struct BackgroundProfileTests {
    @Test func freeDesignIncludesTheChosenSceneAndLeavesTheCameraPositionClear() {
        let design = BackgroundDesign(scene: .alps, style: .watercolor, light: .evening, position: .right)
        let context = design.context(notes: "  Ein See im Tal.\n")
        let prompt = BackgroundProfile().prompt(context: context)

        #expect(prompt.contains("16:9"))
        #expect(prompt.contains("Alpen"))
        #expect(prompt.contains("Aquarell"))
        #expect(prompt.contains("Abendlicht"))
        #expect(prompt.contains("rechten Bilddrittel"))
        #expect(prompt.contains("Ein See im Tal."))
        #expect(!prompt.contains("Bildmitte"))
        #expect(!prompt.contains("Profil"))
        #expect(!prompt.contains("Referenzbild"))
    }

    @Test func profileAndReferencesArePreservedWithoutUnrequestedStyleOrLocalName() {
        let asset = BackgroundAsset(id: UUID(), name: "Logo", filename: "logo.png")
        let profile = BackgroundProfile(name: "Marke", prePrompt: "Logo links oben", assets: [asset])
        let design = BackgroundDesign(name: "Internes Projekt")
        let prompt = profile.prompt(context: design.context(notes: "  \n"))

        #expect(prompt.contains("Marke"))
        #expect(prompt.contains("Logo links oben"))
        #expect(prompt.contains("Referenzbild"))
        #expect(prompt.contains("Bildmitte"))
        #expect(!prompt.contains("Automatisch"))
        #expect(!prompt.contains("Internes Projekt"))
    }

    @Test func freeDesignNeedsAnIdeaOrNotesAndTogglingAnIdeaKeepsTheNotes() {
        var design = BackgroundDesign()
        #expect(!design.canGenerate(notes: " \n", profile: nil))
        #expect(design.canGenerate(notes: "Blick auf Zürich", profile: nil))
        #expect(design.canGenerate(notes: "", profile: BackgroundProfile(name: "Studio")))
        design.scene = .atelier
        #expect(design.canGenerate(notes: "", profile: nil))
        #expect(design.context(notes: "Blick auf Zürich").contains("Blick auf Zürich"))
        design.scene = nil
        #expect(!design.context(notes: "Blick auf Zürich").contains("Atelier"))
    }

    @Test func profilesAndAssetCopiesSurviveReloadAndEditing() throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        var profile = BackgroundProfile(name: "Studio", prePrompt: "Warme Farben, dezentes Logo")
        let data = Data([1, 2, 3])
        let saved = try store.save(profile, importing: [.init(name: "logo.png", data: data, fileExtension: "png")])
        let reloaded = try store.load()
        #expect(reloaded == saved)
        profile = try #require(reloaded.first)
        let asset = try #require(profile.assets.first)
        let path = try store.assetURL(asset)
        #expect(try Data(contentsOf: path) == data)
        profile.prePrompt = "Kühle Farben"
        _ = try store.save(profile, importing: [])
        #expect(try store.load().count == 1)
        #expect(try store.load().first?.prePrompt == "Kühle Farben")
        #expect(FileManager.default.fileExists(atPath: path.path))
        profile.assets = []
        _ = try store.save(profile, importing: [])
        #expect(!FileManager.default.fileExists(atPath: path.path))
        #expect(try store.delete(profile.id).isEmpty)
        #expect(try store.load().isEmpty)
    }

    @Test func deleteRetainsOtherProfilesAndTheirAssets() throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let first = BackgroundProfile(name: "A")
        let second = BackgroundProfile(name: "B")
        _ = try store.save(first, importing: [.init(name: "a.png", data: Data([1]), fileExtension: "png")])
        let profiles = try store.save(second, importing: [.init(name: "b.png", data: Data([2]), fileExtension: "png")])
        let remaining = try store.delete(first.id)
        #expect(remaining.map(\.id) == [second.id])
        let asset = try #require(profiles.last?.assets.first)
        #expect(try Data(contentsOf: store.assetURL(asset)) == Data([2]))
    }

    @Test func corruptManifestIsNotOverwritten() throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        try FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
        let path = store.directory.appendingPathComponent("profiles.json")
        let invalid = Data("invalid JSON".utf8)
        try invalid.write(to: path)
        #expect(throws: (any Error).self) { try store.save(BackgroundProfile(name: "New"), importing: []) }
        #expect(try Data(contentsOf: path) == invalid)
    }

    @Test func emptyNameAndPathTraversalAreRejected() throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        #expect(throws: BackgroundError.self) { try store.save(BackgroundProfile(name: " \n"), importing: []) }
        let asset = BackgroundAsset(id: UUID(), name: "Bad", filename: "../outside.png")
        #expect(throws: BackgroundError.self) { try store.assetURL(asset) }
    }

    private func temporaryStore() -> BackgroundProfileStore {
        BackgroundProfileStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    }
}

extension BackgroundProfileTests {
    @Test func oversizedEditRetainsStoredProfileAndFiles() throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let item = BackgroundAssetImport(name: "Stil", data: Data([1]), fileExtension: "png")
        let saved = try store.save(BackgroundProfile(name: "Original"), importing: [item])
        var edited = try #require(saved.first)
        let file = try store.assetURL(#require(edited.assets.first))
        let handle = try FileHandle(forWritingTo: file)
        try handle.truncate(atOffset: UInt64(BackgroundReferences.maximumBytes - 1))
        try handle.close()
        edited.name = "Neu"
        #expect(try store.references(edited.assets, pending: [item]).byteCount == BackgroundReferences.maximumBytes)
        #expect(throws: BackgroundError.self) { try store.save(edited, importing: [item, item]) }
        #expect(try store.load() == saved)
        #expect(try FileManager.default.contentsOfDirectory(atPath: file.deletingLastPathComponent().path).count == 1)
    }

    @Test func promptOmitsEmptyInstructionsAndHandlesReferences() {
        var profile = BackgroundProfile(name: "Studio", prePrompt: "  \n")
        let empty = profile.prompt(context: "   ")
        #expect(empty.contains("Studio"))
        #expect(!empty.contains("Zusätzlicher Kontext"))
        #expect(!empty.contains("Referenzbild"))
        #expect(!empty.contains("Feste Vorgaben"))
        profile.assets = [BackgroundAsset(id: UUID(), name: "Vorlage", filename: "image.png")]
        profile.prePrompt = "   Wald  "
        let prompt = profile.prompt(context: "  Morgenlicht  ")
        #expect(prompt.contains("Referenzbild"))
        #expect(prompt.contains("Wald\n\n"))
        #expect(prompt.contains("\nMorgenlicht\n"))
    }

    @Test func editsDoNotRemoveUnrelatedFilesOrSharedReferences() throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let profile = BackgroundProfile(name: "  Studio  ")
        let first = try #require(store.save(profile, importing: [
            .init(name: "logo.png", data: Data([1]), fileExtension: "png")
        ]).first)
        #expect(first.name == "Studio")
        let url = try store.assetURL(#require(first.assets.first))
        let unrelated = url.deletingLastPathComponent().appendingPathComponent("unrelated.png")
        try Data([2]).write(to: unrelated)
        let second = BackgroundProfile(name: "Küche", assets: first.assets)
        _ = try store.save(second, importing: [])
        _ = try store.delete(first.id)
        #expect(try Data(contentsOf: url) == Data([1]))
        _ = try store.delete(second.id)
        #expect(!FileManager.default.fileExists(atPath: url.path))
        #expect(try Data(contentsOf: unrelated) == Data([2]))
    }

    @Test func symbolicLinksCannotSubstituteOrEraseOtherFiles() throws {
        let store = temporaryStore()
        let files = FileManager.default
        defer { try? files.removeItem(at: store.directory) }
        let other = store.directory.appendingPathComponent("Other")
        try files.createDirectory(at: other, withIntermediateDirectories: true)
        let outside = other.appendingPathComponent("outside.png")
        try Data([9]).write(to: outside)
        let assets = store.directory.appendingPathComponent("Assets")
        try files.createSymbolicLink(at: assets, withDestinationURL: other)
        let asset = BackgroundAsset(id: UUID(), name: "Bild", filename: "outside.png")
        #expect(throws: BackgroundError.self) { try store.assetURL(asset) }
        #expect(throws: BackgroundError.self) {
            try store.save(BackgroundProfile(name: "Neu"), importing: [
                .init(name: "test.png", data: Data([1]), fileExtension: "png")
            ])
        }
        #expect(try files.contentsOfDirectory(atPath: other.path) == ["outside.png"])
        try files.removeItem(at: assets)
        try files.createDirectory(at: assets, withIntermediateDirectories: true)
        try files.createSymbolicLink(at: assets.appendingPathComponent(asset.filename), withDestinationURL: outside)
        #expect(throws: BackgroundError.self) { try store.assetURL(asset) }
        #expect(try Data(contentsOf: outside) == Data([9]))
    }
}
