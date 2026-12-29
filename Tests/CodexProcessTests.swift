import Foundation
import Testing
@testable import CodexServerKit

@MainActor
struct CodexProcessTests {
    @Test func exchangesLargeJSONLinesWithoutBlockingAndPreservesMessageBoundaries() async throws {
        let process = try fixture("while IFS= read -r line; do printf '%s\\n%s\\n' \"$line\" '{\"notification\":true}'; done")
        defer { process.stop() }
        let message = Data("{\"image\":\"\(String(repeating: "a", count: 256 * 1024))\"}".utf8)
        try await process.send(message)
        #expect(try await process.receive() == message)
        #expect(try await process.receive() == Data("{\"notification\":true}".utf8))
    }

    @Test func readsSplitAndBatchedResponsesAndIgnoresStderr() async throws {
        let process = try fixture("printf 'diagnostic only' >&2; printf '{\"id\":'; printf '1}\\n{\"id\":2}\\n'; IFS= read -r line")
        defer { process.stop() }
        #expect(try await process.receive() == Data("{\"id\":1}".utf8))
        #expect(try await process.receive() == Data("{\"id\":2}".utf8))
    }

    @Test func acceptsExactLimitAndRejectsOversizeLineBeforeNewline() async throws {
        let process = try CodexProcess(executable: URL(fileURLWithPath: "/bin/sh"),
                                       arguments: ["-c", "printf '\\n1234\\n\\n12345'"], maximumMessageSize: 4)
        defer { process.stop() }
        #expect(try await process.receive() == Data("1234".utf8))
        do {
            _ = try await process.receive()
            Issue.record("An unterminated line over the limit must fail")
        } catch { #expect(error.localizedDescription.contains("zu groß")) }
    }

    @Test func rejectsOversizeWriteWithoutSendingAPartialLine() async throws {
        let process = try CodexProcess(executable: URL(fileURLWithPath: "/bin/cat"), arguments: [], maximumMessageSize: 4)
        defer { process.stop() }
        await #expect(throws: CodexProcessError.self) { try await process.send(Data("12345".utf8)) }
        try await process.send(Data("1234".utf8))
        #expect(try await process.receive() == Data("1234".utf8))
    }

    @Test func cancellingAReaderAllowsAnotherReadOfTheSameProcess() async throws {
        let process = try fixture("IFS= read -r line; printf '%s\\n' \"$line\"")
        defer { process.stop() }
        let (ready, signal) = AsyncStream<Void>.makeStream()
        let reader = Task {
            signal.yield(())
            signal.finish()
            return try await process.receive()
        }
        for await _ in ready { break }
        reader.cancel()
        await #expect(throws: CancellationError.self) { try await reader.value }
        let next = Data("still available".utf8)
        try await process.send(next)
        #expect(try await process.receive() == next)
    }

    @Test func unexpectedExitDoesNotForwardRawCLIDiagnostics() async throws {
        let process = try fixture("printf 'private-local-settings' >&2; printf 'ready\\n'; IFS= read -r line; exit 7")
        defer { process.stop() }
        #expect(try await process.receive() == Data("ready".utf8))
        try await process.send(Data())
        do {
            _ = try await process.receive()
            Issue.record("An unexpected exit must fail")
        } catch {
            #expect(error is CodexProcessError)
            #expect(!error.localizedDescription.contains("private-local-settings"))
        }
    }

    @Test func unexpectedExitFailsPendingReceive() async throws {
        let process = try fixture("exit 7")
        defer { process.stop() }
        await #expect(throws: CodexProcessError.self) { try await process.receive() }
    }

    @Test func stopReleasesPendingReceiveAndTerminatesOwnedProcess() async throws {
        let process = try fixture("IFS= read -r line")
        let receive = Task { try await process.receive() }
        await Task.yield()
        process.stop()
        process.stop()
        await #expect(throws: CancellationError.self) { try await receive.value }
        await #expect(throws: CancellationError.self) { try await process.send(Data()) }
        for _ in 0..<300 {
            if !process.isRunning { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(!process.isRunning)
    }

    @Test(arguments: [true, false])
    func stopUnblocksLargeWriteEvenWhenChildIgnoresTermination(cancelTask: Bool) async throws {
        let process = try fixture("trap '' TERM; printf 'ready\\n'; exec /bin/sleep 30")
        defer { process.stop() }
        #expect(try await process.receive() == Data("ready".utf8))
        let (ready, signal) = AsyncStream<Void>.makeStream()
        let write = Task {
            signal.yield(())
            signal.finish()
            try await process.send(Data(repeating: 65, count: 1024 * 1024))
        }
        for await _ in ready { break }
        if cancelTask {
            write.cancel()
            await #expect(throws: CancellationError.self) { try await write.value }
        } else {
            process.stop()
            await #expect(throws: (any Error).self) { try await write.value }
        }
        for _ in 0..<300 {
            if !process.isRunning { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(!process.isRunning)
    }

    @Test func findsHomebrewWhenFinderPathIsMinimal() throws {
        let url = try CodexExecutable.locate(environment: ["PATH": "/usr/bin:/bin"], isExecutable: { $0 == "/opt/homebrew/bin/codex" })
        #expect(url.path == "/opt/homebrew/bin/codex")
    }

    @Test func skipsExecutableDirectoriesAndAcceptsCLIInstalledViaSymlink() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let first = root.appendingPathComponent("first")
        let second = root.appendingPathComponent("second")
        try FileManager.default.createDirectory(at: first.appendingPathComponent("codex"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: second, withIntermediateDirectories: true)
        let link = second.appendingPathComponent("codex")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: URL(fileURLWithPath: "/bin/sh"))
        let executable = try CodexExecutable.locate(environment: ["PATH": ".:\(first.path):\(second.path)"])
        #expect(executable.path == link.path)
    }

    @Test func findsCodexInPerUserApplicationsFolder() throws {
        let home = URL(fileURLWithPath: "/Users/example")
        let path = "/Users/example/Applications/Codex.app/Contents/Resources/codex"
        #expect(try CodexExecutable.locate(environment: [:], home: home, isExecutable: { $0 == path }).path == path)
    }

    @Test func prefersExplicitPathAndRejectsMissingCLI() throws {
        let url = try CodexExecutable.locate(environment: ["PATH": "/custom/bin:/usr/bin"], isExecutable: { $0.hasSuffix("/codex") })
        #expect(url.path == "/custom/bin/codex")
        #expect(throws: CodexProcessError.self) { try CodexExecutable.locate(isExecutable: { _ in false }) }
    }

    private func fixture(_ script: String) throws -> CodexProcess {
        try CodexProcess(executable: URL(fileURLWithPath: "/bin/sh"), arguments: ["-c", script])
    }
}
