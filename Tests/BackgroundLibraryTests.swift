import Foundation
import Testing
@testable import BackgroundKit

struct BackgroundLibraryTests {
    @Test func generatedImagesSurviveReloadWithoutOverwritingEarlierImages() throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        #expect(try store.load().isEmpty)
        let first = try #require(store.save(Data([1, 2]), name: "Studio").first)
        let second = try #require(store.save(Data([3, 4]), name: "Studio").first)

        let reloaded = try BackgroundLibraryStore(directory: store.directory).load()
        #expect(reloaded.map(\.id) == [second.id, first.id])
        #expect(reloaded.map(\.name) == ["Studio", "Studio"])
        #expect(try Data(contentsOf: store.imageURL(first)) == Data([1, 2]))
        #expect(try Data(contentsOf: store.imageURL(second)) == Data([3, 4]))
    }

    @Test func legacyBackgroundIsImportedOnceAndRetainedWhenAddingImages() throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        try FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
        let legacy = store.directory.appendingPathComponent("last-background.png")
        let data = Data([5, 6])
        try data.write(to: legacy)

        let imported = try #require(store.load().first)
        #expect(try store.load().map(\.id) == [imported.id])
        #expect(try Data(contentsOf: store.imageURL(imported)) == data)
        #expect(try Data(contentsOf: legacy) == data)
        _ = try store.save(Data([7]), name: "Neu")
        #expect(try store.load().last == imported)
        #expect(try store.load().count == 2)
    }

    @Test func libraryImagesRemainAvailableAfterDeletingTheirProfile() throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let profiles = BackgroundProfileStore(directory: store.directory)
        let profile = BackgroundProfile(name: "Studio")
        _ = try profiles.save(profile, importing: [])
        let image = try #require(store.save(Data([8]), name: profile.name).first)
        _ = try profiles.delete(profile.id)

        #expect(try store.load() == [image])
        #expect(try Data(contentsOf: store.imageURL(image)) == Data([8]))
    }

    @Test func corruptLibraryIsNotOverwritten() throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let entry = try #require(store.save(Data([1]), name: "Studio").first)
        let manifest = store.imageURL(entry).deletingLastPathComponent().appendingPathComponent("library.json")
        let invalid = Data("invalid JSON".utf8)
        try invalid.write(to: manifest)

        #expect(throws: (any Error).self) { try store.save(Data([2]), name: "Neu") }
        #expect(throws: (any Error).self) { try store.setFavorite(true, for: entry.id) }
        #expect(throws: (any Error).self) { try store.delete(entry.id) }
        #expect(try Data(contentsOf: manifest) == invalid)
        #expect(try Data(contentsOf: store.imageURL(entry)) == Data([1]))
    }

    @Test func oldManifestGainsFavoritesWithoutChangingIDsDatesOrOrder() throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let entry = try #require(store.save(Data([1, 2]), name: "Büro").first)
        let manifest = store.imageURL(entry).deletingLastPathComponent().appendingPathComponent("library.json")
        let old = [["id": entry.id.uuidString, "name": entry.name, "createdAt": 1.5]] as [[String: Any]]
        let bytes = try JSONSerialization.data(withJSONObject: old)
        try bytes.write(to: manifest, options: .atomic)
        let original = try #require(store.load().first)
        #expect(!original.isFavorite)
        #expect(original.createdAt == Date(timeIntervalSinceReferenceDate: 1.5))
        #expect(try Data(contentsOf: manifest) == bytes)

        let newer = try #require(store.save(Data([3]), name: "Büro").first)
        let updated = try store.setFavorite(true, for: entry.id)
        #expect(updated.map(\.id) == [newer.id, original.id])
        #expect(updated.map(\.isFavorite) == [false, true])
        #expect(try store.load() == updated)
        #expect(try store.setFavorite(false, for: entry.id) == [newer, original])
        #expect(try Data(contentsOf: store.imageURL(entry)) == Data([1, 2]))
    }

    @Test func searchAndFavoriteFilterCombine() {
        let studio = GeneratedBackground(name: "Weißes Büro · generiert", isFavorite: true)
        let other = GeneratedBackground(name: "Büro")
        #expect(studio.matches("  BÜRO ", favoritesOnly: true))
        #expect(!other.matches("Büro", favoritesOnly: true))
        #expect(other.matches("Büro", favoritesOnly: false))
        #expect(!studio.matches("Wald", favoritesOnly: true))
        #expect(studio.matches("", favoritesOnly: true))
        #expect(other.matches(" ", favoritesOnly: false))
    }

    @Test func exportUsesTheExactFileAndAValidSuggestedFilename() async throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let photo = try backgroundJPEG(width: 48, height: 24)
        let png = try await BackgroundImages.shared.prepare(photo).png
        let entry = try #require(store.save(png, name: "../Büro:Bild.PNG").first)
        let other = try #require(store.save(photo, name: "Kein PNG").first)
        #expect(entry.exportName == "Büro Bild")
        #expect(GeneratedBackground(name: "/:.").exportName == "Hintergrund")
        #expect(GeneratedBackground(name: String(repeating: "🌊", count: 300)).exportName.utf8.count <= 240)
        #expect(try store.exportPNG(entry) == png)
        #expect(throws: BackgroundError.self) { try store.exportPNG(other) }
        let sizes = try store.fileSizes(for: [entry, other])
        #expect(sizes == [entry.id: Int64(png.count), other.id: Int64(photo.count)])
        try Data([1, 2, 3]).write(to: store.imageURL(entry))
        #expect(throws: BackgroundError.self) { try store.exportPNG(entry) }
    }

    @Test func incompleteOrDamagedLibraryPNGIsNeverAppliedOrExportedAndCanStillBeDeleted() async throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let images = BackgroundImages()
        let png = try await images.prepare(backgroundJPEG(width: 48, height: 24)).png
        let entry = try #require(store.save(png, name: "Studio").first)
        let url = try store.validatedImageURL(entry)
        #expect(try store.exportPNG(entry) == png)
        #expect(try await images.readPNG(url).height == 48)

        var damaged = png
        damaged[damaged.endIndex - 1] ^= 1 // Only the IEND checksum changes.
        for invalid in [png.prefix(png.count / 2), png.dropLast(12), damaged] {
            try invalid.write(to: url, options: .atomic)
            #expect(throws: BackgroundError.self) { try store.exportPNG(entry) }
            await #expect(throws: BackgroundError.self) { try await images.readPNG(url) }
            #expect(try store.load() == [entry])
            #expect(try Data(contentsOf: url) == invalid)
        }
        #expect(try store.delete(entry.id).isEmpty)
    }

    @Test func deletingAnOlderEntryPreservesNewEntriesAndUnrelatedFiles() throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let original = try #require(store.save(Data([1, 2]), name: "Büro").first)
        let newer = try #require(store.save(Data([3]), name: "Büro").first)
        let stranger = store.imageURL(GeneratedBackground(name: "Nicht in Mediathek"))
        try Data([5, 6]).write(to: stranger)
        #expect(try store.delete(original.id) == [newer])
        #expect(!FileManager.default.fileExists(atPath: store.imageURL(original).path))
        #expect(try Data(contentsOf: store.imageURL(newer)) == Data([3]))
        #expect(throws: BackgroundError.self) { try store.delete(original.id) }
        #expect(throws: BackgroundError.self) { try store.setFavorite(true, for: original.id) }
        #expect(throws: BackgroundError.self) { try store.exportPNG(original) }
        #expect(try store.load() == [newer])
        #expect(try Data(contentsOf: stranger) == Data([5, 6]))
    }

    @Test func deletedLegacyEntryDoesNotReappearAndMissingFilesCanBeRemoved() throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        try FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
        let legacy = store.directory.appendingPathComponent("last-background.png")
        try Data([5]).write(to: legacy)
        let entry = try #require(store.load().first)
        try FileManager.default.removeItem(at: store.imageURL(entry))
        #expect(try store.fileSizes(for: [entry]).isEmpty)
        #expect(throws: BackgroundError.self) { try store.validatedImageURL(entry) }
        #expect(try store.delete(entry.id).isEmpty)
        #expect(try store.load().isEmpty)
        #expect(try Data(contentsOf: legacy) == Data([5]))
    }

    @Test(arguments: [false, true])
    func unexpectedDirectoryOrSymlinkCannotBeOpenedOrDeleted(asLink: Bool) throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let entry = try #require(store.save(Data([1]), name: "Büro").first)
        let url = store.imageURL(entry)
        try FileManager.default.removeItem(at: url)
        let protected: URL
        if asLink {
            protected = store.directory.appendingPathComponent("outside.png")
            try FileManager.default.createSymbolicLink(at: url, withDestinationURL: protected)
        } else {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
            protected = url.appendingPathComponent("untouched")
        }
        try Data([4, 5]).write(to: protected)
        #expect(try store.fileSizes(for: [entry]).isEmpty)
        #expect(throws: BackgroundError.self) { try store.validatedImageURL(entry) }
        #expect(throws: BackgroundError.self) { try store.exportPNG(entry) }
        #expect(throws: BackgroundError.self) { try store.delete(entry.id) }
        #expect(try store.load() == [entry])
        #expect(try Data(contentsOf: protected) == Data([4, 5]))
    }

    @Test func linkedLibraryCannotDeleteImagesInAnotherDirectory() throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let entry = try #require(store.save(Data([1]), name: "Büro").first)
        let library = store.imageURL(entry).deletingLastPathComponent()
        let other = store.directory.appendingPathComponent("Andere", isDirectory: true)
        try FileManager.default.moveItem(at: library, to: other)
        try FileManager.default.createSymbolicLink(at: library, withDestinationURL: other)
        #expect(throws: BackgroundError.self) { try store.delete(entry.id) }
        #expect(throws: BackgroundError.self) { try store.save(Data([2]), name: "Neu") }
        #expect(throws: BackgroundError.self) { try store.setFavorite(true, for: entry.id) }
        #expect(try Data(contentsOf: other.appendingPathComponent(store.imageURL(entry).lastPathComponent)) == Data([1]))
    }

    @Test func repeatedIDsAreRejectedBeforeMutation() throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let entry = try #require(store.save(Data([4]), name: "Büro").first)
        let manifest = store.imageURL(entry).deletingLastPathComponent().appendingPathComponent("library.json")
        let repeated = try JSONEncoder().encode([entry, entry])
        try repeated.write(to: manifest)
        #expect(throws: BackgroundError.self) { try store.delete(entry.id) }
        #expect(throws: BackgroundError.self) { try store.setFavorite(true, for: entry.id) }
        #expect(try Data(contentsOf: manifest) == repeated)
        #expect(try Data(contentsOf: store.imageURL(entry)) == Data([4]))
    }

    @Test func unexpectedFolderAtIndexPathBlocksChangesWithoutDamagingImages() throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let entry = try #require(store.save(Data([7]), name: "Büro").first)
        let manifest = store.imageURL(entry).deletingLastPathComponent().appendingPathComponent("library.json")
        try FileManager.default.removeItem(at: manifest)
        try FileManager.default.createDirectory(at: manifest, withIntermediateDirectories: false)
        let protected = manifest.appendingPathComponent("untouched")
        try Data([8]).write(to: protected)
        #expect(throws: BackgroundError.self) { try store.load() }
        #expect(throws: BackgroundError.self) { try store.delete(entry.id) }
        #expect(throws: BackgroundError.self) { try store.save(Data([9]), name: "Neu") }
        #expect(try Data(contentsOf: store.imageURL(entry)) == Data([7]))
        #expect(try Data(contentsOf: protected) == Data([8]))
    }

    private func temporaryStore() -> BackgroundLibraryStore {
        BackgroundLibraryStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    }
}
