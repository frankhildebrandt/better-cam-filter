import Foundation
import os
import Testing
@testable import BackgroundKit

@MainActor
struct CodexBackgroundClientTests {
    @Test(arguments: [true, false])
    func connectionCheckOnlyPerformsHandshakeAndClosesTransport(automatic: Bool) async throws {
        let mock = MockCodexConnection()
        var endpoints: [URL?] = []
        let client = CodexBackgroundClient(connect: { endpoints.append($0); return mock })
        let address = automatic ? "ignored" : "ws://localhost:7654"
        try await client.checkConnection(address: address, automaticallyStartServer: automatic)
        #expect(endpoints == [automatic ? nil : URL(string: address)])
        #expect(mock.sent.compactMap { $0["method"] as? String } == ["initialize", "initialized"])
        #expect(mock.wasCancelled)
    }

    @Test func invalidEndpointAndPreCancelledCheckDoNotOpenConnections() async {
        let client = CodexBackgroundClient(connect: { _ in
            Issue.record("Unexpected transport")
            return MockCodexConnection()
        })
        await #expect(throws: BackgroundError.self) {
            try await client.checkConnection(address: "ws://example.org", automaticallyStartServer: false)
        }
        let check = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try await client.checkConnection(address: "", automaticallyStartServer: true)
        }
        await #expect(throws: CancellationError.self) { try await check.value }
    }

    @Test func malformedHandshakeCannotReportSuccess() async {
        let mock = MockCodexConnection()
        mock.handshakeResult = NSNull()
        let client = CodexBackgroundClient(connect: { _ in mock })
        await #expect(throws: BackgroundError.self) {
            try await client.checkConnection(address: "", automaticallyStartServer: true)
        }
        #expect(mock.sent.count == 1)
        #expect(mock.wasCancelled)
    }

    @Test func booleanAndUnrelatedResponseIDsDoNotMatchHandshake() async throws {
        let mock = MockCodexConnection()
        mock.incoming = [["id": true, "error": ["message": "boolean id"]],
                         ["id": 42, "error": ["message": "unknown id"]]]
        let client = CodexBackgroundClient(connect: { _ in mock })
        try await client.checkConnection(address: "", automaticallyStartServer: true)
        #expect(mock.incoming.isEmpty)
    }

    @Test(arguments: [false, true])
    func stalledHandshakeTimesOutAndReleasesClientForRetry(generating: Bool) async throws {
        let stalled = MockCodexConnection()
        stalled.pauseHandshake = true
        let retry = MockCodexConnection()
        var attempts = [stalled, retry]
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let client = CodexBackgroundClient(connectionTimeout: .milliseconds(200), connect: { _ in attempts.removeFirst() })
        do {
            if generating {
                _ = try await client.generate(profile: BackgroundProfile(name: "Probe"), context: "", store: store,
                                              address: "", status: { _ in })
            } else {
                try await client.checkConnection(address: "", automaticallyStartServer: true)
            }
            Issue.record("Stalled handshake must time out")
        } catch {
            #expect(error.localizedDescription.contains("Zeitüberschreitung"))
        }
        #expect(stalled.wasCancelled)
        #expect(stalled.sent.compactMap { $0["method"] as? String } == ["initialize"])
        try await client.checkConnection(address: "", automaticallyStartServer: true)
        #expect(retry.wasCancelled)
    }

    @Test(arguments: [true, false])
    func cancellationAndShutdownReleasePendingHandshake(shutdown: Bool) async {
        let mock = MockCodexConnection()
        mock.pauseHandshake = true
        let client = CodexBackgroundClient(connect: { _ in mock })
        let check = Task { try await client.checkConnection(address: "", automaticallyStartServer: true) }
        await mock.waitUntilPaused()
        if shutdown { client.shutdown() } else { check.cancel() }
        await #expect(throws: CancellationError.self) { try await check.value }
        #expect(mock.wasCancelled)
        #expect(mock.sent.count == 1)
    }

    @Test func automaticModeUsesOwnedConnectionAndManualModeUsesConfiguredEndpoint() async throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        var endpoints: [URL?] = []
        let client = CodexBackgroundClient(connect: { endpoints.append($0); return MockCodexConnection() })
        _ = try await client.generate(profile: BackgroundProfile(name: "Studio"), context: "", store: store,
                                      address: "invalid-unused-address", status: { _ in })
        _ = try await client.generate(profile: BackgroundProfile(name: "Studio"), context: "", store: store,
                                      address: "ws://localhost:9876", automaticallyStartServer: false, status: { _ in })
        #expect(endpoints.count == 2)
        #expect(endpoints[0] == nil)
        #expect(endpoints[1]?.absoluteString == "ws://localhost:9876")
    }

    @Test func sendsEveryAssetAndCombinesFixedAndAdditionalContext() async throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let photo = try backgroundJPEG(width: 48, height: 24)
        let bytes = try await BackgroundImages.shared.prepare(photo).png
        let profiles = try store.save(BackgroundProfile(name: "Marke", prePrompt: "Immer blaue Wände"), importing: [
            .init(name: "logo.png", data: bytes, fileExtension: "png"),
            .init(name: "style.png", data: photo, fileExtension: "png")
        ])
        let profile = try #require(profiles.first)
        let mock = MockCodexConnection()
        let client = CodexBackgroundClient(connect: { _ in mock })
        let result = try await client.generate(profile: profile, context: "Abendlicht", store: store,
                                               address: "ws://127.0.0.1:4500", status: { _ in })
        #expect(result == mock.image)
        let initialize = try #require(mock.sent.first)
        #expect(initialize["method"] as? String == "initialize")
        #expect(mock.sent[1]["method"] as? String == "initialized")
        let start = try #require(mock.sent.first { $0["method"] as? String == "turn/start" })
        let params = try #require(start["params"] as? [String: Any])
        let inputs = try #require(params["input"] as? [[String: Any]])
        #expect(inputs.count == 3)
        let text = try #require(inputs.first?["text"] as? String)
        #expect(text.contains("Immer blaue Wände"))
        #expect(text.contains("Abendlicht"))
        let thread = try #require(mock.sent.first { $0["method"] as? String == "thread/start" })
        let workspace = try #require((thread["params"] as? [String: Any])?["cwd"] as? String)
        #expect(workspace.hasPrefix(store.directory.path))
        #expect(text.contains("background.png im aktuellen Arbeitsverzeichnis"))
        #expect(!text.contains(store.directory.path))
        #expect(!text.contains("/background.png"))
        #expect(inputs.dropFirst().allSatisfy { $0["url"] as? String == "data:image/png;base64,\(bytes.base64EncodedString())" })
        _ = try await client.generate(profile: profile, context: "Morgenlicht", store: store,
                                       address: "ws://127.0.0.1:4500", status: { _ in })
        let turns = mock.sent.filter { $0["method"] as? String == "turn/start" }
        #expect(turns.count == 2)
        let second = try #require((turns.last?["params"] as? [String: Any])?["input"] as? [[String: Any]])
        #expect(second.count == 3)
        #expect((second[0]["text"] as? String)?.contains("Abendlicht") == false)
        #expect((second[0]["text"] as? String)?.contains("Morgenlicht") == true)
        #expect(second.dropFirst().allSatisfy { $0["url"] as? String == "data:image/png;base64,\(bytes.base64EncodedString())" })
    }

    @Test func readsServerSideImageAfterEarlyCompletionEvents() async throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let mock = MockCodexConnection(serverFile: true)
        let client = CodexBackgroundClient(connect: { _ in mock })
        let result = try await client.generate(profile: BackgroundProfile(name: "Studio"), context: "", store: store,
                                               address: "ws://localhost:4500", status: { _ in })
        #expect(result == mock.image)
        let read = try #require(mock.sent.first { $0["method"] as? String == "fs/readFile" })
        #expect((read["params"] as? [String: Any])?["path"] as? String == "/server/generated.png")
        let workspaces = try FileManager.default.contentsOfDirectory(
            at: store.directory.appendingPathComponent("Generations"), includingPropertiesForKeys: nil)
        #expect(workspaces.isEmpty)
    }

    @Test func ignoresEventsFromBeforeTurnStartAndPreservesImageInSparseSummary() async throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let mock = MockCodexConnection()
        mock.incoming = [["method": "turn/completed", "params": [
            "threadId": "thread-1", "turn": ["id": "turn-1", "status": "failed"]
        ]]]
        mock.includeSparseSummary = true
        let client = CodexBackgroundClient(connect: { _ in mock })
        let data = try await client.generate(profile: BackgroundProfile(name: "Studio"), context: "", store: store,
                                             address: "", status: { _ in })
        #expect(data == mock.image)
        #expect(!mock.sent.contains { $0["method"] as? String == "fs/readFile" })
    }

    @Test func propagatesFailedTurnAndDeclinesInteractiveApproval() async throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let mock = MockCodexConnection(failure: true)
        let client = CodexBackgroundClient(connect: { _ in mock })
        do {
            _ = try await client.generate(profile: BackgroundProfile(name: "Studio"), context: "", store: store,
                                          address: "ws://127.0.0.1:4500", status: { _ in })
            Issue.record("A failed turn must throw")
        } catch { #expect(error.localizedDescription == "Usage limit reached") }
        let decline = try #require(mock.sent.first { $0["id"] as? Int == 77 })
        #expect((decline["result"] as? [String: Any])?["decision"] as? String == "decline")
    }

    @Test func missingAssetFailsBeforeSendingAnything() async throws {
        let store = temporaryStore()
        let mock = MockCodexConnection()
        let client = CodexBackgroundClient(connect: { _ in mock })
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let profile = BackgroundProfile(name: "Studio", assets: [BackgroundAsset(id: UUID(), name: "Missing", filename: "missing.png")])
        await #expect(throws: (any Error).self) {
            try await client.generate(profile: profile, context: "", store: store,
                                      address: "ws://127.0.0.1:4500", status: { _ in })
        }
        #expect(mock.sent.isEmpty)
    }

    @Test func unreadableReferenceIsRejectedBeforeOpeningTransport() async throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let photo = try backgroundJPEG(width: 48, height: 24)
        let png = try await BackgroundImages.shared.prepare(photo).png
        let profile = try #require(try store.save(BackgroundProfile(name: "Studio"), importing: [
            .init(name: "Marke.png", data: png, fileExtension: "png")
        ]).first)
        let file = try store.assetURL(#require(profile.assets.first))
        try Data(repeating: 1, count: png.count).write(to: file)
        let client = CodexBackgroundClient { _ in
            Issue.record("Corrupt reference must not open the transport")
            return MockCodexConnection()
        }
        do {
            _ = try await client.generate(profile: profile, context: "", store: store, address: "", status: { _ in })
            Issue.record("Corrupt reference must fail")
        } catch { #expect(error.localizedDescription.contains("Marke.png")) }
    }

    @Test func combinedReferenceLimitIsCheckedBeforeOpeningTransport() async throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let profiles = try store.save(BackgroundProfile(name: "Studio"), importing: [
            .init(name: "first.png", data: Data([1]), fileExtension: "png"),
            .init(name: "second.png", data: Data([2]), fileExtension: "png")
        ])
        let profile = try #require(profiles.first)
        // Sparse files exercise the real metadata check without allocating the image buffers.
        for asset in profile.assets {
            let handle = try FileHandle(forWritingTo: store.assetURL(asset))
            try handle.truncate(atOffset: 23 * 1024 * 1024)
            try handle.close()
        }
        let client = CodexBackgroundClient(connect: { _ in
            Issue.record("Oversized assets must fail before connecting")
            return MockCodexConnection()
        })
        do {
            _ = try await client.generate(profile: profile, context: "", store: store, address: "", status: { _ in })
            Issue.record("Oversized assets must fail")
        } catch {
            #expect(error.localizedDescription.contains("45 MiB"))
        }
        let workspaces = try FileManager.default.contentsOfDirectory(
            at: store.directory.appendingPathComponent("Generations"), includingPropertiesForKeys: nil)
        #expect(workspaces.isEmpty)
    }

    @Test func cancellationInterruptsTurnAndClosesPendingReceive() async throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let mock = MockCodexConnection(pause: true)
        let client = CodexBackgroundClient(connect: { _ in mock })
        let generation = Task {
            try await client.generate(profile: BackgroundProfile(name: "Studio"), context: "", store: store,
                                      address: "ws://127.0.0.1:4500", status: { _ in })
        }
        await mock.waitUntilPaused()
        await #expect(throws: BackgroundError.self) {
            try await client.checkConnection(address: "", automaticallyStartServer: true)
        }
        #expect(!mock.wasCancelled)
        await client.interrupt()
        await #expect(throws: CancellationError.self) { try await generation.value }
        let interrupt = try #require(mock.sent.first { $0["method"] as? String == "turn/interrupt" })
        let params = try #require(interrupt["params"] as? [String: Any])
        #expect(params["threadId"] as? String == "thread-1")
        #expect(params["turnId"] as? String == "turn-1")
    }

    @Test func interruptClosesTransportEvenWhenServerStopsReading() async throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let mock = MockCodexConnection(pause: true)
        mock.pauseInterrupt = true
        let client = CodexBackgroundClient(connect: { _ in mock })
        let generation = Task {
            try await client.generate(profile: BackgroundProfile(name: "Studio"), context: "", store: store,
                                      address: "", status: { _ in })
        }
        await mock.waitUntilPaused()
        await client.interrupt()
        await #expect(throws: CancellationError.self) { try await generation.value }
        #expect(mock.wasCancelled)
        #expect(mock.sent.last?["method"] as? String == "turn/interrupt")
    }

    @Test func rejectsRemoteEndpointsAndDecodesInlineData() throws {
        #expect(throws: BackgroundError.self) { try CodexBackgroundClient.endpoint("ws://example.com:4500") }
        #expect(throws: BackgroundError.self) { try CodexBackgroundClient.endpoint("https://127.0.0.1:4500") }
        #expect(throws: BackgroundError.self) { try CodexBackgroundClient.endpoint("ws://localhost:0") }
        #expect(throws: BackgroundError.self) { try CodexBackgroundClient.endpoint("ws://localhost:65536") }
        #expect(throws: BackgroundError.self) { try CodexBackgroundClient.endpoint("ws://user:pass@localhost:4500") }
        #expect(throws: BackgroundError.self) { try CodexBackgroundClient.endpoint("ws://localhost:4500/?token=foo") }
        #expect(throws: BackgroundError.self) { try CodexBackgroundClient.endpoint("ws://localhost:4500/#secret") }
        #expect(try CodexBackgroundClient.endpoint("ws://[::1]:4500").port == 4500)
        #expect(CodexBackgroundClient.imageData("data:image/png;base64,AQID") == Data([1, 2, 3]))
        #expect(CodexBackgroundClient.imageData("") == nil)
    }

    private func temporaryStore() -> BackgroundProfileStore {
        BackgroundProfileStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    }
}

/// Exercises the actual JSON-RPC client, including notifications arriving before turn/start's response.
@MainActor
private final class MockCodexConnection: CodexConnection {
    var sent: [[String: Any]] = []
    var incoming: [[String: Any]] = []
    let image = Data([137, 80, 78, 71])
    let serverFile: Bool
    let failure: Bool
    let pause: Bool
    var handshakeResult: Any = [String: Any]()
    var pauseHandshake = false
    var pauseInterrupt = false
    var includeSparseSummary = false
    private nonisolated let cancelled = OSAllocatedUnfairLock(initialState: false)
    var wasCancelled: Bool { cancelled.withLock { $0 } }
    private var pendingInterrupt: CheckedContinuation<Void, any Error>?
    private var pendingReceive: CheckedContinuation<Data, any Error>?
    private var pauseObserver: CheckedContinuation<Void, Never>?

    init(serverFile: Bool = false, failure: Bool = false, pause: Bool = false) {
        self.serverFile = serverFile; self.failure = failure; self.pause = pause
    }

    func send(_ data: Data) async throws {
        let message = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        sent.append(message)
        guard let method = message["method"] as? String, let id = message["id"] else { return }
        switch method {
        case "initialize":
            if !pauseHandshake { incoming.append(["id": id, "result": handshakeResult]) }
        case "thread/start": incoming.append(["id": id, "result": ["thread": ["id": "thread-1"]]])
        case "turn/start":
            if pause {
                incoming.append(["id": id, "result": ["turn": ["id": "turn-1", "status": "inProgress"]]])
                return
            }
            let item: [String: Any] = serverFile
                ? ["type": "imageGeneration", "status": "completed", "savedPath": "/server/generated.png", "fileId": "file-1"]
                : ["type": "imageGeneration", "id": "image-1", "status": "completed", "result": image.base64EncodedString()]
            // A different client's notification must be ignored.
            incoming.append(["method": "turn/completed", "params": ["threadId": "other", "turn": ["id": "turn-1", "status": "failed"]]])
            if failure {
                incoming.append(["id": 77, "method": "item/commandExecution/requestApproval", "params": [:]])
            }
            incoming.append(["method": "item/completed", "params": ["threadId": "thread-1", "turnId": "turn-1", "item": item]])
            var turn: [String: Any] = [
                "id": "turn-1", "status": failure ? "failed" : "completed", "error": ["message": "Usage limit reached"]
            ]
            if includeSparseSummary {
                turn["items"] = [["type": "imageGeneration", "id": "image-1", "result": NSNull()]]
            }
            incoming.append(["method": "turn/completed", "params": ["threadId": "thread-1", "turn": turn]])
            incoming.append(["id": id, "result": ["turn": ["id": "turn-1", "status": "inProgress"]]])
        case "fs/readFile": incoming.append(["id": id, "result": ["dataBase64": image.base64EncodedString()]])
        case "turn/interrupt":
            if pauseInterrupt { try await withCheckedThrowingContinuation { pendingInterrupt = $0 } }
        default: throw BackgroundError.message("Unexpected request: \(method)")
        }
    }

    func receive() async throws -> Data {
        if incoming.isEmpty && (pause || pauseHandshake) {
            return try await withCheckedThrowingContinuation {
                pendingReceive = $0
                pauseObserver?.resume()
                pauseObserver = nil
            }
        }
        guard !incoming.isEmpty else { throw BackgroundError.message("No queued mock response") }
        return try JSONSerialization.data(withJSONObject: incoming.removeFirst())
    }

    func waitUntilPaused() async {
        if pendingReceive != nil { return }
        await withCheckedContinuation { pauseObserver = $0 }
    }

    nonisolated func cancel() {
        cancelled.withLock { $0 = true }
        Task { @MainActor in
            pendingInterrupt?.resume(throwing: CancellationError())
            pendingInterrupt = nil
            pendingReceive?.resume(throwing: CancellationError())
            pendingReceive = nil
        }
    }
}
