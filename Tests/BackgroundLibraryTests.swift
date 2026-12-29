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
        #expect(try Data(contentsOf: manifest) == invalid)
        #expect(try Data(contentsOf: store.imageURL(entry)) == Data([1]))
    }

    private func temporaryStore() -> BackgroundLibraryStore {
        BackgroundLibraryStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    }
}
