import Foundation

private let maximumCodexMessageSize = 64 * 1024 * 1024

private extension BackgroundImages {
    func codexReferences(_ assets: [BackgroundAsset], store: BackgroundProfileStore) throws -> [String] {
        let files = try store.references(assets).files
        var payload = BackgroundReferences()
        return try zip(assets, files).map { asset, file in
            try autoreleasepool {
                try Task.checkCancellation()
                let handle = try FileHandle(forReadingFrom: file.url)
                defer { try? handle.close() }
                guard let data = try handle.read(upToCount: file.size + 1), data.count == file.size else {
                    throw BackgroundError.message("Ein Referenzbild wurde während der Vorbereitung geändert. Bitte erneut versuchen.")
                }
                // Rebuild the payload from decoded pixels, including for legacy copies.
                // A damaged or replaced file must never be forwarded as arbitrary bytes.
                let png: Data
                do { png = try prepare(data).png }
                catch is CancellationError { throw CancellationError() }
                catch { throw BackgroundError.message("„\(asset.name)“ ist kein lesbares Referenzbild. Bitte erneut importieren.") }
                try payload.include(size: png.count)
                return "data:image/png;base64,\(png.base64EncodedString())"
            }
        }
    }
}

@MainActor
protocol CodexConnection: Sendable {
    func send(_ data: Data) async throws
    func receive() async throws -> Data
    nonisolated func cancel()
}

/// Large JSON objects contain the entire image. Keep the work off the UI actor
/// and pass UTF-8 bytes straight through XPC without building another String.
private actor CodexPayloads {
    func encode(_ message: [String: any Sendable]) throws -> Data {
        let data = try JSONSerialization.data(withJSONObject: message, options: .withoutEscapingSlashes)
        guard data.count <= maximumCodexMessageSize else {
            throw BackgroundError.message("Die Codex-Anfrage ist zu groß. Bitte kürze den Text oder entferne Referenzbilder.")
        }
        return data
    }

    func decode(_ data: Data) throws -> sending [String: Any] {
        guard let message = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw BackgroundError.message("Ungültige Antwort vom Codex App Server.")
        }
        return message
    }

    func image(_ encoded: String) -> Data? {
        CodexBackgroundClient.imageData(encoded)
    }
}

/// A local server must not redirect a WebSocket handshake (and later profile data) elsewhere.
private final class CodexWebSocketDelegate: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

private final class CodexWebSocketConnection: CodexConnection {
    private let session: URLSession
    private let socket: URLSessionWebSocketTask

    init(url: URL) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 900
        session = URLSession(configuration: configuration, delegate: CodexWebSocketDelegate(), delegateQueue: nil)
        socket = session.webSocketTask(with: url)
        socket.maximumMessageSize = maximumCodexMessageSize
        socket.resume()
    }

    nonisolated func send(_ data: Data) async throws {
        try await socket.send(.string(String(decoding: data, as: UTF8.self)))
    }

    nonisolated func receive() async throws -> Data {
        switch try await socket.receive() {
        case .string(let text): return Data(text.utf8)
        case .data(let bytes): return bytes
        @unknown default: throw BackgroundError.message("Unbekannte Antwort vom Codex App Server.")
        }
    }

    nonisolated func cancel() {
        socket.cancel(with: .goingAway, reason: nil)
        session.invalidateAndCancel()
    }
}

/// One connection and fresh thread per image, so profile/context never leaks between generations.
@MainActor
final class CodexBackgroundClient {
    private var connection: (any CodexConnection)?
    private let payloads = CodexPayloads()
    private let connect: (URL?) -> any CodexConnection
    private let connectionTimeout: Duration
    private var isBusy = false
    private var nextID = 0
    private var threadID: String?
    private var turnID: String?
    private var stopReason: (any Error)?

    init(connectionTimeout: Duration = .seconds(15), connect: @escaping (URL?) -> any CodexConnection = { url in
        if let url { return CodexWebSocketConnection(url: url) }
        return CodexXPCConnection()
    }) {
        self.connectionTimeout = connectionTimeout
        self.connect = connect
    }

    static func endpoint(_ address: String) throws -> URL {
        guard let url = URL(string: address), url.scheme == "ws",
              let host = url.host, ["127.0.0.1", "localhost", "[::1]", "::1"].contains(host),
              url.user == nil, url.password == nil, url.fragment == nil, url.query == nil,
              url.port.map({ (1...65535).contains($0) }) ?? true else {
            throw BackgroundError.message("Bitte einen lokalen App Server angeben, z. B. ws://127.0.0.1:4500.")
        }
        return url
    }

    /// Only perform the protocol handshake. Do not start a thread or transmit any profile data.
    func checkConnection(address: String, automaticallyStartServer: Bool) async throws {
        try await withConnection(address: address, automaticallyStartServer: automaticallyStartServer) {}
    }

    func generate(profile: BackgroundProfile, context: String, store: BackgroundProfileStore,
                  address: String, automaticallyStartServer: Bool = true, status: (String) -> Void) async throws -> Data {
        try Task.checkCancellation()
        let workspace = try store.generationDirectory()
        defer { try? FileManager.default.removeItem(at: workspace) }
        var input: [[String: String]] = []
        return try await withConnection(address: address, automaticallyStartServer: automaticallyStartServer,
                                        operationTimeout: .seconds(900), prepare: {
            // Validate every asset before opening the transport. Never silently omit a reference.
            if !profile.assets.isEmpty { status("Referenzbilder werden vorbereitet …") }
            let references = try await BackgroundImages.shared.codexReferences(profile.assets, store: store)
            let prompt = profile.prompt(context: context)
            input = [["type": "text", "text": prompt]] + references.map { ["type": "image", "url": $0] }
            status(automaticallyStartServer ? "Starte Codex …" : "Verbinde mit Codex …")
        }) {
            let thread = try await request("thread/start", params: [
                "cwd": workspace.path, "approvalPolicy": "never", "sandbox": "workspace-write",
                "config": ["features.image_generation": true], "ephemeral": true
            ])
            guard let id = (thread["thread"] as? [String: Any])?["id"] as? String else {
                throw BackgroundError.message("Codex hat keinen Thread zurückgegeben.")
            }
            threadID = id
            status("Codex erzeugt deinen Hintergrund …")
            // Some servers emit completion before the turn/start response. Ignore unrelated
            // notifications, especially large streaming image deltas and other clients' events.
            var earlyEvents: [[String: Any]] = []
            let response = try await request("turn/start", params: ["threadId": id, "input": input]) { message in
                guard let params = message["params"] as? [String: Any], params["threadId"] as? String == id,
                      let method = message["method"] as? String else { return }
                if method == "turn/completed" ||
                    (["item/started", "item/completed"].contains(method) &&
                     (params["item"] as? [String: Any])?["type"] as? String == "imageGeneration") {
                    earlyEvents.append(message)
                }
            }
            input.removeAll()
            guard let started = response["turn"] as? [String: Any], let startedID = started["id"] as? String else {
                throw BackgroundError.message("Codex hat keine Generierung gestartet.")
            }
            turnID = startedID
            var generated: [String: Any]?
            var buffered = earlyEvents.makeIterator()
            while true {
                try checkActive()
                let message: [String: Any]
                if let event = buffered.next() { message = event }
                else { message = try await receive() }
                if try await respondToServerRequest(message) { continue }
                guard let params = message["params"] as? [String: Any], params["threadId"] as? String == id else { continue }
                let method = message["method"] as? String
                if method == "item/completed", params["turnId"] as? String == startedID,
                   let item = params["item"] as? [String: Any], item["type"] as? String == "imageGeneration" {
                    generated = item
                }
                if method == "item/started", params["turnId"] as? String == startedID,
                   let item = params["item"] as? [String: Any], item["type"] as? String == "imageGeneration" {
                    status("Bild wird gerendert …")
                }
                if method == "turn/completed", let turn = params["turn"] as? [String: Any], turn["id"] as? String == startedID {
                    turnID = nil
                    guard turn["status"] as? String == "completed" else {
                        let error = (turn["error"] as? [String: Any])?["message"] as? String
                        throw BackgroundError.message(error ?? "Die Bildgenerierung wurde unterbrochen.")
                    }
                    for item in turn["items"] as? [[String: Any]] ?? [] where item["type"] as? String == "imageGeneration" {
                        // A final summary can repeat an image without its large inline payload.
                        // Keep the earlier details only when both events describe the same item.
                        if let previous = generated, let itemID = item["id"] as? String, previous["id"] as? String == itemID {
                            generated = previous.merging(item) { old, new in new is NSNull ? old : new }
                        } else { generated = item }
                    }
                    break
                }
            }
            status("Hintergrund wird geladen …")
            if let failure = generated?["failure"] as? [String: Any], failure["type"] as? String == "usageLimitExceeded" {
                throw BackgroundError.message("Das Codex-Nutzungslimit für Bildgenerierung ist erreicht. Bitte später erneut versuchen.")
            }
            if let encoded = generated?["result"] as? String, let data = await payloads.image(encoded) { return data }
            // savedPath is server-side; fs/readFile also works when the app sandbox cannot read that path.
            let path = generated?["savedPath"] as? String ?? workspace.appendingPathComponent("background.png").path
            do {
                let file = try await request("fs/readFile", params: ["path": path])
                if let encoded = file["dataBase64"] as? String, let data = await payloads.image(encoded) { return data }
            } catch {
                throw BackgroundError.message("Codex hat kein lesbares Bild geliefert. Prüfe, ob dein Codex-Konto Bildgenerierung unterstützt. \(error.localizedDescription)")
            }
            throw BackgroundError.message("Codex hat kein Bild geliefert. Prüfe die Bildgenerierung in deinem Codex App Server.")
        }
    }

    private func withConnection<Output>(address: String, automaticallyStartServer: Bool, operationTimeout: Duration? = nil,
                                        prepare: () async throws -> Void = {},
                                        operation: () async throws -> Output) async throws -> Output {
        try Task.checkCancellation()
        guard !isBusy else { throw BackgroundError.message("Codex ist bereits beschäftigt.") }
        let url = try automaticallyStartServer ? nil : Self.endpoint(address)
        isBusy = true
        defer { isBusy = false; stopReason = nil }
        try await prepare()
        try checkActive()
        let connection = connect(url)
        self.connection = connection
        nextID = 0
        // A non-responsive server must not consume the full image generation timeout.
        let handshake = deadline(after: connectionTimeout)
        defer {
            handshake.cancel()
            connection.cancel()
            self.connection = nil
            threadID = nil
            turnID = nil
        }
        do {
            let value = try await withTaskCancellationHandler {
                let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0"
                _ = try await request("initialize", params: [
                    "clientInfo": ["name": "bettercam", "title": "BetterCam", "version": version],
                    "capabilities": ["experimentalApi": true]
                ])
                try await send(["method": "initialized", "params": [String: String]()])
                try checkActive()
                handshake.cancel()
                let timer = operationTimeout.map { deadline(after: $0) }
                defer { timer?.cancel() }
                return try await operation()
            } onCancel: { connection.cancel() }
            try checkActive()
            return value
        } catch {
            // XPC and URLSession report different errors when their transport is cancelled.
            try checkActive()
            throw error
        }
    }

    private func deadline(after duration: Duration) -> Task<Void, Never> {
        Task {
            do { try await Task.sleep(for: duration) }
            catch { return }
            guard !Task.isCancelled else { return }
            await stop(BackgroundError.message("Zeitüberschreitung bei der Verbindung mit Codex. Bitte erneut versuchen."))
        }
    }

    private func checkActive() throws {
        try Task.checkCancellation()
        if let stopReason { throw stopReason }
    }

    func interrupt() async { await stop(CancellationError()) }

    /// Allow a best-effort turn/interrupt, but a stalled write must not hang cancellation.
    private func stop(_ reason: any Error) async {
        guard isBusy, stopReason == nil else { return }
        stopReason = reason
        guard let connection else { return }
        defer { connection.cancel() }
        guard let threadID, let turnID else { return }
        let deadline = Task {
            try await Task.sleep(for: .seconds(2))
            connection.cancel()
        }
        defer { deadline.cancel() }
        nextID += 1
        try? await connection.send(payloads.encode(["id": nextID, "method": "turn/interrupt",
                                                     "params": ["threadId": threadID, "turnId": turnID]]))
    }

    /// Synchronously invalidate XPC so the helper also stops during application termination.
    func shutdown() {
        guard isBusy else { return }
        stopReason = CancellationError()
        connection?.cancel()
    }

    nonisolated static func imageData(_ encoded: String) -> Data? {
        let payload: String
        if encoded.hasPrefix("data:") {
            guard let separator = encoded.firstIndex(of: ",") else { return nil }
            payload = String(encoded[encoded.index(after: separator)...])
        } else { payload = encoded }
        guard let data = Data(base64Encoded: payload), !data.isEmpty else { return nil }
        return data
    }

    private func request(_ method: String, params: [String: any Sendable],
                         notification: ([String: Any]) -> Void = { _ in }) async throws -> [String: Any] {
        try checkActive()
        nextID += 1
        let id = nextID
        try await send(["id": id, "method": method, "params": params])
        while true {
            try checkActive()
            let message = try await receive()
            if message["method"] != nil {
                if try await respondToServerRequest(message) { continue }
                notification(message)
                continue
            }
            // JSONSerialization bridges true to NSNumber(1), which also casts to Int.
            guard let replyID = message["id"] as? NSNumber, CFGetTypeID(replyID) != CFBooleanGetTypeID(),
                  replyID as? Int == id else { continue }
            if let error = message["error"] as? [String: Any] {
                throw BackgroundError.message(error["message"] as? String ?? "Fehler im Codex App Server.")
            }
            guard let result = message["result"] as? [String: Any] else {
                throw BackgroundError.message("Ungültige Antwort vom Codex App Server.")
            }
            return result
        }
    }

    private func respondToServerRequest(_ message: [String: Any]) async throws -> Bool {
        guard let method = message["method"] as? String else { return false }
        let id: any Sendable
        if let text = message["id"] as? String { id = text }
        else if let number = message["id"] as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() { id = number }
        else { return false }
        if method == "item/commandExecution/requestApproval" || method == "item/fileChange/requestApproval" {
            try await send(["id": id, "result": ["decision": "decline"]])
        } else {
            let error: [String: any Sendable] = ["code": -32601, "message": "BetterCam unterstützt diese interaktive Anfrage nicht."]
            try await send(["id": id, "error": error])
        }
        return true
    }

    private func send(_ message: [String: any Sendable]) async throws {
        guard let connection else { throw BackgroundError.message("Keine Verbindung zum Codex App Server.") }
        let data = try await payloads.encode(message)
        try checkActive()
        try await connection.send(data)
    }

    private func receive() async throws -> [String: Any] {
        guard let connection else { throw BackgroundError.message("Keine Verbindung zum Codex App Server.") }
        let data = try await connection.receive()
        try checkActive()
        let message = try await payloads.decode(data)
        try checkActive()
        return message
    }
}
