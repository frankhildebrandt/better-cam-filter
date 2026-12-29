import AppKit
import Combine
import Foundation

/// Runs the app's controller with a temporary library and a local protocol double.
@MainActor
enum VerifyBackgroundSettings {
    static func run() async throws {
        let suite = "de.bettercam.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let store = BackgroundProfileStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(suite))
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: store.directory)
        }

        let camera = CameraModel(defaults: defaults)
        let check = Connection(), first = Connection(), second = Connection()
        let delayed = Connection(), storageFailure = Connection()
        var connections = [check, first, second, delayed, storageFailure]
        let client = CodexBackgroundClient { url in
            precondition(url?.absoluteString == "ws://localhost:4501")
            return connections.removeFirst()
        }
        let model = BackgroundModel(store: store, defaults: defaults, client: client)
        let library = model.library
        precondition(model.automaticallyStartServer && !model.canGenerate)
        let pendingDeletion = BackgroundProfile(name: "Alt")
        try model.save(pendingDeletion, imports: [])
        model.context = "Nur für das alte Profil"
        let profile = BackgroundProfile(name: "Probe")
        try model.save(profile, imports: [])
        precondition(model.context.isEmpty)
        // Settings confirms deletion of A after another window already selected B.
        model.deleteProfile(pendingDeletion.id)
        precondition(model.profiles == [profile] && model.selectedProfileID == profile.id)
        model.automaticallyStartServer = false
        model.serverAddress = "ws://localhost:4501"
        model.serverAddress = "ws://user:password@localhost:4501"
        precondition(!model.canGenerate && defaults.string(forKey: "codexServerAddress") == "ws://localhost:4501")
        await model.checkConnection()
        precondition(connections.count == 5)
        model.serverAddress = "  ws://localhost:4501  "
        await model.checkConnection()
        precondition(model.connectionCheck == .connected && check.methods == ["initialize", "initialized"])
        let restored = BackgroundModel(store: store, defaults: defaults, client: client)
        precondition(!restored.automaticallyStartServer && restored.serverAddress == "ws://localhost:4501")
        precondition(restored.selectedProfileID == model.selectedProfileID && restored.canGenerate)
        model.serverAddress = "ws://localhost:4501"
        precondition(model.connectionCheck == .idle)

        // The first turn ends while its interruption is still in flight. Its eventual
        // reply must not cancel the next turn or overwrite its result.
        model.generate(camera: camera)
        await first.waitForTurn()
        let cancel = Task { await model.cancel() }
        await waitForCompletion(model)
        precondition(model.error == nil && library.contents.images.isEmpty && !camera.backgroundEnabled)
        model.generate(camera: camera)
        await second.waitForTurn()
        first.finishInterrupt()
        await cancel.value
        guard let context = CGContext(data: nil, width: 16, height: 9, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue),
              let image = context.makeImage(),
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            throw BackgroundError.message("Das Testbild konnte nicht erstellt werden.")
        }
        try second.complete(with: png)
        await waitForCompletion(model)
        precondition(model.error == nil && library.contents.images.count == 1 && model.generatedImage != nil)
        let entry = library.contents.images[0]
        precondition(entry.isGenerated == true)
        let folder = BackgroundFolder(name: "Probe")
        precondition(library.update { try $0.saveFolder(folder) })
        library.quickScope = .folder(folder.id)
        func select(_ entry: GeneratedBackground) async {
            library.select(entry, camera: camera)
            while library.isLoadingImage { await Task.yield() }
        }
        precondition(camera.backgroundEnabled && camera.backgroundLibraryID == entry.id)
        await model.importBackground(store.directory.appendingPathComponent("missing.png"), camera: camera)
        precondition(library.error != nil && camera.backgroundLibraryID == entry.id)
        await model.importBackground(library.imageURL(entry), camera: camera)
        precondition(library.error == nil && library.contents.images.count == 2 && camera.backgroundLibraryID != entry.id)

        precondition(library.contents.images.first?.folderID == folder.id && library.quickAccess.count == 1)
        precondition(library.contents.images.first?.isGenerated == false)

        // A truncated PNG can still decode to a blank ImageIO thumbnail. Keep the active image.
        let selected = camera.backgroundLibraryID
        let selectedRevision = camera.backgroundRevision
        let intact = try Data(contentsOf: library.imageURL(entry))
        try intact.dropLast(12).write(to: library.imageURL(entry), options: .atomic) // Missing IEND
        await select(entry)
        precondition(library.error != nil && camera.backgroundLibraryID == selected)
        precondition(camera.backgroundEnabled && camera.backgroundRevision == selectedRevision)
        await model.importBackground(library.imageURL(entry), camera: camera)
        precondition(library.error != nil && library.contents.images.count == 2 && camera.backgroundRevision == selectedRevision)
        do {
            _ = try await library.exportPNG(entry)
            preconditionFailure("An incomplete PNG must never be exported")
        } catch is BackgroundError {}
        try intact.write(to: library.imageURL(entry), options: .atomic)
        await select(entry)
        precondition(library.error == nil && camera.backgroundLibraryID == entry.id)
        model.generate(camera: camera)
        await delayed.waitForTurn()
        camera.backgroundEnabled = false
        try delayed.complete(with: png)
        await waitForCompletion(model)
        precondition(!camera.backgroundEnabled && camera.backgroundLibraryID == entry.id)
        precondition(model.error == nil && library.contents.images.count == 3)

        // A bad library must stop a request before the user spends quota. Also cover
        // a failure that first appears after the server has already started working.
        let manifest = store.directory.appendingPathComponent("Library/library.json")
        let original = try Data(contentsOf: manifest)
        let corrupt = Data("invalid".utf8)
        try corrupt.write(to: manifest, options: .atomic)
        model.generate(camera: camera)
        precondition(!model.isGenerating && model.error != nil && connections.count == 1)
        precondition(model.status.isEmpty && model.generatedImage == nil)
        try original.write(to: manifest, options: .atomic)
        model.generate(camera: camera)
        await storageFailure.waitForTurn()
        try corrupt.write(to: manifest, options: .atomic)
        try storageFailure.complete(with: png)
        await waitForCompletion(model)
        precondition(model.hasUnsavedImage && !model.canGenerate && model.generatedImage != nil)
        model.retrySave()
        precondition(model.hasUnsavedImage && library.contents.images.count == 3)
        try original.write(to: manifest, options: .atomic)
        model.retrySave()
        precondition(!model.hasUnsavedImage && model.error == nil && library.contents.images.count == 4)
        precondition(!camera.backgroundEnabled && camera.backgroundLibraryID == entry.id)
        let revision = camera.backgroundRevision
        let retried = library.contents.images[0]
        library.edit([entry.id], camera: camera) { $0.isFavorite.toggle() }
        let reloaded = BackgroundModel(store: store, defaults: defaults, client: client)
        precondition(reloaded.library.contents == library.contents && reloaded.library.contents.images.last?.isFavorite == true)
        let sizes = try await library.libraryFileSizes()
        let exported = try await library.exportPNG(entry)
        let stored = try Data(contentsOf: library.imageURL(entry))
        precondition(sizes.count == 4 && sizes[entry.id] == Int64(stored.count) && exported == stored)

        // Turning replacement off keeps the selected image, including while a delete dialog is open.
        library.edit([entry.id], camera: camera) { $0.isTrashed = true }
        precondition(library.error != nil && library.contents == reloaded.library.contents)
        precondition(!camera.backgroundEnabled && camera.backgroundRevision == revision)
        precondition(FileManager.default.fileExists(atPath: library.imageURL(entry).path))
        await select(retried)
        library.edit([retried.id], camera: camera) { $0.isTrashed = true }
        precondition(library.error != nil && library.contents.images.count == 4 && model.generatedImage != nil)
        precondition(camera.backgroundEnabled && camera.backgroundLibraryID == retried.id)
        await select(entry)
        let activeRevision = camera.backgroundRevision
        library.edit([retried.id], camera: camera) { $0.isTrashed = true }
        precondition(model.generatedImage == nil && model.status.isEmpty)
        precondition(library.contents.images.first?.isTrashed == true)
        precondition(FileManager.default.fileExists(atPath: library.imageURL(retried).path))
        library.purge([retried.id, entry.id])
        precondition(library.error == nil && library.contents.images.count == 3 && library.contents.images.last?.isFavorite == true)
        precondition(!FileManager.default.fileExists(atPath: library.imageURL(retried).path))
        precondition(camera.backgroundRevision == activeRevision && camera.backgroundEnabled && camera.backgroundLibraryID == entry.id)
        await select(retried)
        precondition(library.error != nil && camera.backgroundRevision == activeRevision)
        // A free design can be saved without activating it or exposing its library name.
        model.selectedProfileID = nil
        precondition(!model.canGenerate)
        let freeform = BackgroundModel(store: store, defaults: defaults, client: client)
        precondition(freeform.selectedProfileID == nil)
        model.design.scene = .alps
        model.design.name = "  Mein lokaler Name  "
        model.design.position = .right
        precondition(model.canGenerate)
        let custom = Connection()
        connections.append(custom)
        model.generate(camera: camera, activate: false)
        await custom.waitForTurn()
        precondition(custom.prompt.contains("Alpen") && custom.prompt.contains("rechten Bilddrittel"))
        precondition(!custom.prompt.contains("Mein lokaler Name"))
        try custom.complete(with: png)
        await waitForCompletion(model)
        precondition(library.contents.images.first?.name == "Mein lokaler Name")
        precondition(camera.backgroundRevision == activeRevision && camera.backgroundLibraryID == entry.id)
        model.design = BackgroundDesign()
        model.selectedProfileID = profile.id
        model.deleteProfile(profile.id)
        precondition(!model.canGenerate && model.generatedImage == nil && library.contents.images.count == 4)
        print("Background settings, connection check, cancellation, image activation, export, favorites and protected deletion passed.")
    }

    private static func waitForCompletion(_ model: BackgroundModel) async {
        for await running in model.$isGenerating.values where !running { return }
    }

    private final class Connection: CodexConnection {
        var methods = [String]()
        var prompt = ""
        private var reply: Data?
        private var pending: CheckedContinuation<Data, any Error>?
        private var turnStarted: CheckedContinuation<Void, Never>?
        private var interrupted: CheckedContinuation<Void, Never>?

        func send(_ data: Data) async throws {
            let message = try JSONSerialization.jsonObject(with: data) as! [String: Any]
            let method = message["method"] as! String
            methods.append(method)
            let result: [String: Any]
            switch method {
            case "initialize": result = [:]
            case "initialized": return
            case "thread/start": result = ["thread": ["id": "test"]]
            case "turn/start":
                let params = message["params"] as? [String: Any]
                let input = params?["input"] as? [[String: Any]]
                prompt = input?.first?["text"] as? String ?? ""
                result = ["turn": ["id": "turn"]]
            case "turn/interrupt":
                pending?.resume(throwing: CancellationError())
                pending = nil
                await withCheckedContinuation { interrupted = $0 }
                return
            default: preconditionFailure("Unexpected Codex method \(method)")
            }
            reply = try JSONSerialization.data(withJSONObject: ["id": message["id"]!, "result": result])
        }

        func receive() async throws -> Data {
            if let reply { self.reply = nil; return reply }
            return try await withCheckedThrowingContinuation {
                pending = $0
                turnStarted?.resume()
                turnStarted = nil
            }
        }

        func waitForTurn() async {
            if pending == nil { await withCheckedContinuation { turnStarted = $0 } }
        }

        func finishInterrupt() {
            interrupted?.resume()
            interrupted = nil
        }

        func complete(with png: Data) throws {
            let turn: [String: Any] = ["id": "turn", "status": "completed", "items": [
                ["type": "imageGeneration", "result": png.base64EncodedString()]
            ]]
            let event: [String: Any] = ["method": "turn/completed", "params": ["threadId": "test", "turn": turn]]
            pending?.resume(returning: try JSONSerialization.data(withJSONObject: event))
            pending = nil
        }

        nonisolated func cancel() {
            Task { @MainActor in
                pending?.resume(throwing: CancellationError())
                pending = nil
            }
        }
    }
}
