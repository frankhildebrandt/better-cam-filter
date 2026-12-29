import Foundation
import Testing
@testable import BackgroundKit

struct BackgroundLibraryTests {
    @Test func quickAccessReservesRoomForRecentImagesAndNeverRepeatsFavorites() throws {
        let entries = (0..<12).map { GeneratedBackground(name: "Bild \($0)") }
        var library = BackgroundLibrary(images: entries)
        try library.edit(Set(entries[5...].map(\.id))) { $0.isFavorite = true }
        try library.edit([entries[0].id, entries[5].id]) { $0.isTrashed = true }
        #expect(library.quickAccess.map(\.name) == [
            "Bild 6", "Bild 7", "Bild 8", "Bild 9", "Bild 1", "Bild 2", "Bild 3", "Bild 4"
        ])
    }

    @Test func removingAFolderKeepsImagesAndOnlyTrashedCopiesCanBePurged() throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let folder = BackgroundFolder(name: "Studio")
        _ = try store.update { try $0.saveFolder(folder) }
        let a = try #require(store.save(Data([1]), name: "A", folderID: folder.id).images.first)
        let b = try #require(store.save(Data([2]), name: "B", folderID: folder.id).images.first)
        #expect(throws: BackgroundError.self) {
            try store.update { try $0.saveFolder(BackgroundFolder(name: " STUDIO ")) }
        }
        _ = try store.update { library in
            try library.edit([a.id, b.id]) { $0.isTrashed = true }
            library.removeFolder(folder.id)
            try library.edit([b.id]) { $0.isTrashed = false }
        }
        #expect(try store.load().images.allSatisfy { $0.folderID == nil })
        #expect(try Data(contentsOf: store.imageURL(a)) == Data([1]))
        _ = try store.purge([a.id, b.id])
        #expect(try store.load().images.map(\.id) == [b.id])
        #expect(!FileManager.default.fileExists(atPath: store.imageURL(a).path))
        #expect(try Data(contentsOf: store.imageURL(b)) == Data([2]))
    }

    @Test func browsingCombinesSearchSortAndScopeAndHidesTrashedItems() throws {
        let office = BackgroundFolder(name: "Büro")
        let a = GeneratedBackground(name: "Wald 2", folderID: office.id)
        let b = GeneratedBackground(name: "Wald 10", folderID: office.id, isGenerated: true)
        let c = GeneratedBackground(name: "See")
        var library = BackgroundLibrary(images: [c, b, a])
        try library.saveFolder(office)
        try library.edit([a.id, b.id, c.id]) { $0.tags = ["Grün"] }
        try library.edit([c.id]) { $0.isTrashed = true }
        try library.edit([b.id]) { $0.isFavorite = true }

        var filter = BackgroundFilter(scope: .tag("grün"), query: "wald büro", order: .name)
        #expect(filter.results(in: library).map(\.id) == [a.id, b.id])
        filter.scope = .favorites
        #expect(filter.results(in: library).map(\.id) == [b.id])
        filter = BackgroundFilter(scope: .folder(office.id), query: " GRÜN ")
        #expect(filter.results(in: library).map(\.id) == [b.id, a.id])
        #expect(BackgroundFilter(scope: .trash).results(in: library).map(\.id) == [c.id])
        #expect(BackgroundFilter(scope: .generated).results(in: library).map(\.id) == [b.id])
    }

    @Test func existingManifestSupportsFoldersTagsAndFavoritesWithoutMovingThePNG() throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let entry = try #require(store.save(Data([1, 2]), name: "Studio").images.first)
        let path = store.imageURL(entry)
        let legacy = #"[{"id":"\#(entry.id)","name":"Studio","createdAt":42}]"#
        try Data(legacy.utf8).write(to: path.deletingLastPathComponent().appendingPathComponent("library.json"))
        let folder = BackgroundFolder(name: "Arbeit")
        _ = try store.update { library in
            try library.saveFolder(folder)
            try library.edit([entry.id]) {
                $0.name = "  Zürich  "
                $0.tags = [" Reise", "REISE", "", "Team"]
                $0.folderID = folder.id
                $0.isFavorite = true
            }
        }
        let reloaded = try store.load()
        let image = try #require(reloaded.images.first)
        #expect(image.name == "Zürich")
        #expect(image.createdAt == Date(timeIntervalSinceReferenceDate: 42))
        #expect(image.tags == ["Reise", "Team"])
        #expect(image.isFavorite)
        #expect(image.folderID == folder.id)
        #expect(reloaded.folders == [folder])
        #expect(try Data(contentsOf: store.imageURL(image)) == Data([1, 2]))
    }

    @Test func generatedImagesSurviveReloadWithoutOverwritingEarlierImages() throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        #expect(try store.load().images.isEmpty)
        let first = try #require(store.save(Data([1, 2]), name: "Studio").images.first)
        let second = try #require(store.save(Data([3, 4]), name: "Studio").images.first)

        let reloaded = try BackgroundLibraryStore(directory: store.directory).load().images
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

        let imported = try #require(store.load().images.first)
        #expect(try store.load().images.map(\.id) == [imported.id])
        #expect(try Data(contentsOf: store.imageURL(imported)) == data)
        #expect(try Data(contentsOf: legacy) == data)
        _ = try store.save(Data([7]), name: "Neu")
        #expect(try store.load().images.last == imported)
        #expect(try store.load().images.count == 2)
    }

    @Test func libraryImagesRemainAvailableAfterDeletingTheirProfile() throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let profiles = BackgroundProfileStore(directory: store.directory)
        let profile = BackgroundProfile(name: "Studio")
        _ = try profiles.save(profile, importing: [])
        let image = try #require(store.save(Data([8]), name: profile.name).images.first)
        _ = try profiles.delete(profile.id)

        #expect(try store.load().images == [image])
        #expect(try Data(contentsOf: store.imageURL(image)) == Data([8]))
    }

    @Test func corruptLibraryIsNotOverwritten() throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let entry = try #require(store.save(Data([1]), name: "Studio").images.first)
        let manifest = store.imageURL(entry).deletingLastPathComponent().appendingPathComponent("library.json")
        let invalid = Data("invalid JSON".utf8)
        try invalid.write(to: manifest)

        #expect(throws: (any Error).self) { try store.save(Data([2]), name: "Neu") }
        #expect(throws: (any Error).self) { try store.setFavorite(true, for: entry.id) }
        #expect(throws: (any Error).self) { try store.trashAndPurge(entry.id) }
        #expect(try Data(contentsOf: manifest) == invalid)
        #expect(try Data(contentsOf: store.imageURL(entry)) == Data([1]))
    }

    @Test func oldManifestGainsFavoritesWithoutChangingIDsDatesOrOrder() throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let entry = try #require(store.save(Data([1, 2]), name: "Büro").images.first)
        let manifest = store.imageURL(entry).deletingLastPathComponent().appendingPathComponent("library.json")
        let old = [["id": entry.id.uuidString, "name": entry.name, "createdAt": 1.5]] as [[String: Any]]
        let bytes = try JSONSerialization.data(withJSONObject: old)
        try bytes.write(to: manifest, options: .atomic)
        let original = try #require(store.load().images.first)
        #expect(!original.isFavorite)
        #expect(original.createdAt == Date(timeIntervalSinceReferenceDate: 1.5))
        #expect(try Data(contentsOf: manifest) == bytes)

        let newer = try #require(store.save(Data([3]), name: "Büro").images.first)
        let updated = try store.setFavorite(true, for: entry.id)
        #expect(updated.map(\.id) == [newer.id, original.id])
        #expect(updated.map(\.isFavorite) == [false, true])
        #expect(try store.load().images == updated)
        #expect(try store.setFavorite(false, for: entry.id) == [newer, original])
        #expect(try Data(contentsOf: store.imageURL(entry)) == Data([1, 2]))
    }

    @Test func searchAndFavoriteFilterCombine() {
        var studio = GeneratedBackground(name: "Weißes Büro · generiert")
        studio.isFavorite = true
        let other = GeneratedBackground(name: "Büro")
        let library = BackgroundLibrary(images: [studio, other])
        #expect(BackgroundFilter(scope: .favorites, query: "  BÜRO ").results(in: library) == [studio])
        #expect(BackgroundFilter(query: "Büro").results(in: library) == [studio, other])
        #expect(BackgroundFilter(scope: .favorites, query: "Wald").results(in: library).isEmpty)
        #expect(BackgroundFilter(scope: .favorites).results(in: library) == [studio])
        #expect(BackgroundFilter(query: " ").results(in: library) == [studio, other])
    }

    @Test func exportUsesTheExactFileAndAValidSuggestedFilename() async throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let photo = try backgroundJPEG(width: 48, height: 24)
        let png = try await BackgroundImages.shared.prepare(photo).png
        let entry = try #require(store.save(png, name: "../Büro:Bild.PNG").images.first)
        let other = try #require(store.save(photo, name: "Kein PNG").images.first)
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
        let entry = try #require(store.save(png, name: "Studio").images.first)
        let url = try store.validatedImageURL(entry)
        #expect(try store.exportPNG(entry) == png)
        #expect(try await images.readPNG(url).height == 48)

        var damaged = png
        damaged[damaged.endIndex - 1] ^= 1 // Only the IEND checksum changes.
        for invalid in [png.prefix(png.count / 2), png.dropLast(12), damaged] {
            try invalid.write(to: url, options: .atomic)
            #expect(throws: BackgroundError.self) { try store.exportPNG(entry) }
            await #expect(throws: BackgroundError.self) { try await images.readPNG(url) }
            #expect(try store.load().images == [entry])
            #expect(try Data(contentsOf: url) == invalid)
        }
        #expect(try store.trashAndPurge(entry.id).isEmpty)
    }

    @Test func deletingAnOlderEntryPreservesNewEntriesAndUnrelatedFiles() throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let original = try #require(store.save(Data([1, 2]), name: "Büro").images.first)
        let newer = try #require(store.save(Data([3]), name: "Büro").images.first)
        let stranger = store.imageURL(GeneratedBackground(name: "Nicht in Mediathek"))
        try Data([5, 6]).write(to: stranger)
        #expect(try store.trashAndPurge(original.id) == [newer])
        #expect(!FileManager.default.fileExists(atPath: store.imageURL(original).path))
        #expect(try Data(contentsOf: store.imageURL(newer)) == Data([3]))
        #expect(throws: BackgroundError.self) { try store.trashAndPurge(original.id) }
        #expect(throws: BackgroundError.self) { try store.setFavorite(true, for: original.id) }
        #expect(throws: BackgroundError.self) { try store.exportPNG(original) }
        #expect(try store.load().images == [newer])
        #expect(try Data(contentsOf: stranger) == Data([5, 6]))
    }

    @Test func deletedLegacyEntryDoesNotReappearAndMissingFilesCanBeRemoved() throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        try FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
        let legacy = store.directory.appendingPathComponent("last-background.png")
        try Data([5]).write(to: legacy)
        let entry = try #require(store.load().images.first)
        try FileManager.default.removeItem(at: store.imageURL(entry))
        #expect(try store.fileSizes(for: [entry]).isEmpty)
        #expect(throws: BackgroundError.self) { try store.validatedImageURL(entry) }
        #expect(try store.trashAndPurge(entry.id).isEmpty)
        #expect(try store.load().images.isEmpty)
        #expect(try Data(contentsOf: legacy) == Data([5]))
    }

    @Test(arguments: [false, true])
    func unexpectedDirectoryOrSymlinkCannotBeOpenedOrDeleted(asLink: Bool) throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let entry = try #require(store.save(Data([1]), name: "Büro").images.first)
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
        let trash = try store.update { try $0.edit([entry.id]) { $0.isTrashed = true } }
        #expect(throws: BackgroundError.self) { try store.purge([entry.id]) }
        #expect(try store.load() == trash)
        #expect(try Data(contentsOf: protected) == Data([4, 5]))
    }

    @Test func linkedLibraryCannotDeleteImagesInAnotherDirectory() throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let entry = try #require(store.save(Data([1]), name: "Büro").images.first)
        let library = store.imageURL(entry).deletingLastPathComponent()
        let other = store.directory.appendingPathComponent("Andere", isDirectory: true)
        try FileManager.default.moveItem(at: library, to: other)
        try FileManager.default.createSymbolicLink(at: library, withDestinationURL: other)
        #expect(throws: BackgroundError.self) { try store.trashAndPurge(entry.id) }
        #expect(throws: BackgroundError.self) { try store.save(Data([2]), name: "Neu") }
        #expect(throws: BackgroundError.self) { try store.setFavorite(true, for: entry.id) }
        #expect(try Data(contentsOf: other.appendingPathComponent(store.imageURL(entry).lastPathComponent)) == Data([1]))
    }

    @Test func repeatedIDsAreRejectedBeforeMutation() throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let entry = try #require(store.save(Data([4]), name: "Büro").images.first)
        let manifest = store.imageURL(entry).deletingLastPathComponent().appendingPathComponent("library.json")
        let repeated = try JSONEncoder().encode([entry, entry])
        try repeated.write(to: manifest)
        #expect(throws: BackgroundError.self) { try store.trashAndPurge(entry.id) }
        #expect(throws: BackgroundError.self) { try store.setFavorite(true, for: entry.id) }
        #expect(try Data(contentsOf: manifest) == repeated)
        #expect(try Data(contentsOf: store.imageURL(entry)) == Data([4]))
    }

    @Test func unexpectedFolderAtIndexPathBlocksChangesWithoutDamagingImages() throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let entry = try #require(store.save(Data([7]), name: "Büro").images.first)
        let manifest = store.imageURL(entry).deletingLastPathComponent().appendingPathComponent("library.json")
        try FileManager.default.removeItem(at: manifest)
        try FileManager.default.createDirectory(at: manifest, withIntermediateDirectories: false)
        let protected = manifest.appendingPathComponent("untouched")
        try Data([8]).write(to: protected)
        #expect(throws: BackgroundError.self) { try store.load() }
        #expect(throws: BackgroundError.self) { try store.trashAndPurge(entry.id) }
        #expect(throws: BackgroundError.self) { try store.save(Data([9]), name: "Neu") }
        #expect(try Data(contentsOf: store.imageURL(entry)) == Data([7]))
        #expect(try Data(contentsOf: protected) == Data([8]))
    }

    private func temporaryStore() -> BackgroundLibraryStore {
        BackgroundLibraryStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    }
}

private extension BackgroundLibraryStore {
    func setFavorite(_ favorite: Bool, for id: UUID) throws -> [GeneratedBackground] {
        try update { try $0.edit([id]) { $0.isFavorite = favorite } }.images
    }

    func trashAndPurge(_ id: UUID) throws -> [GeneratedBackground] {
        _ = try update { try $0.edit([id]) { $0.isTrashed = true } }
        return try purge([id]).images
    }
}
