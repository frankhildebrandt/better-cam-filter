import Foundation
import Testing
@testable import BackgroundKit

/// Use the actual XPC interface and continuations without launching an installed CLI.
@MainActor
struct CodexXPCConnectionTests {
    @Test func checkUsesTheXPCContract() async throws {
        let service = TestService()
        let listener = NSXPCListener.anonymous()
        listener.delegate = service
        listener.resume()
        defer { listener.invalidate(); withExtendedLifetime(service) {} }
        let transport = CodexXPCConnection(session: NSXPCConnection(listenerEndpoint: listener.endpoint))
        let client = CodexBackgroundClient(connect: { _ in transport })
        try await client.checkConnection(address: "", automaticallyStartServer: true)
        // The channel is closed by the check, including the gap between two requests.
        await #expect(throws: BackgroundError.self) { try await transport.receive() }
    }

    @Test func lossOfTheXPCServiceReleasesAPendingRead() async throws {
        let service = TestService(disconnect: true)
        let listener = NSXPCListener.anonymous()
        listener.delegate = service
        listener.resume()
        defer { listener.invalidate(); withExtendedLifetime(service) {} }
        let transport = CodexXPCConnection(session: NSXPCConnection(listenerEndpoint: listener.endpoint))
        let client = CodexBackgroundClient(connect: { _ in transport })
        do {
            try await client.checkConnection(address: "", automaticallyStartServer: true)
            Issue.record("A disconnected helper must fail the connection check")
        } catch {
            #expect(error.localizedDescription.contains("Hilfsprozess"))
        }
    }
}

private final class TestService: NSObject, NSXPCListenerDelegate, CodexAppServerService {
    private let disconnect: Bool

    init(disconnect: Bool = false) { self.disconnect = disconnect }

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        connection.exportedInterface = NSXPCInterface(with: CodexAppServerService.self)
        connection.exportedObject = self
        connection.resume()
        return true
    }

    func send(_ data: Data, withReply reply: @escaping @Sendable (String?) -> Void) {
        let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard let method = json?["method"] as? String, ["initialize", "initialized"].contains(method) else {
            reply("Unerwartete Nachricht")
            return
        }
        reply(nil)
    }

    func receive(withReply reply: @escaping @Sendable (Data?, String?) -> Void) {
        if disconnect {
            NSXPCConnection.current()?.invalidate()
        } else {
            reply(Data(#"{"id":1,"result":{}}"#.utf8), nil)
        }
    }
}
