import Foundation

/// A private JSONL app-server process, owned by one generation's XPC connection.
@MainActor
final class CodexProcess {
    private let process: Process
    private let input: FileHandle
    private let output: FileHandle
    private var buffer = Data()
    private var messages: [Data] = []
    private var queuedBytes = 0
    private var pending: (id: UUID, continuation: CheckedContinuation<Data, any Error>)?
    private var failure: (any Error)?
    private var stopped = false
    private let maximumMessageSize: Int

    var isRunning: Bool { process.isRunning }

    init(executable: URL? = nil, arguments: [String] = ["app-server", "--listen", "stdio://"],
         maximumMessageSize: Int = 64 * 1024 * 1024) throws {
        self.maximumMessageSize = maximumMessageSize
        let executable = try executable ?? CodexExecutable.locate()
        process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.environment = CodexExecutable.environment(for: executable)
        process.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
        let stdin = Pipe(), stdout = Pipe()
        input = stdin.fileHandleForWriting
        _ = fcntl(input.fileDescriptor, F_SETNOSIGPIPE, 1)
        output = stdout.fileHandleForReading
        process.standardInput = stdin
        process.standardOutput = stdout
        // Raw CLI diagnostics can contain paths and private configuration. Only surface
        // structured server errors and BetterCam's own transport diagnostics.
        process.standardError = FileHandle.nullDevice
        try process.run()
        output.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil }
            // Preserve the FIFO ordering of successive fragments, including EOF.
            DispatchQueue.main.async { [weak self] in self?.consume(data) }
        }
    }

    func send(_ data: Data) async throws {
        try Task.checkCancellation()
        if let failure { throw failure }
        guard !stopped else { throw CancellationError() }
        guard data.count <= maximumMessageSize else {
            throw CodexProcessError.message("Die Codex-Anfrage ist zu groß.")
        }
        var line = data
        line.append(0x0A)
        let input = input
        // Large reference images must not block the actor draining stdout.
        try await withTaskCancellationHandler {
            let result = await Task.detached { [line] in try input.write(contentsOf: line) }.result
            try Task.checkCancellation()
            try result.get()
        } onCancel: { Task { @MainActor in self.stop() } }
    }

    func receive() async throws -> Data {
        try Task.checkCancellation()
        if !messages.isEmpty {
            let message = messages.removeFirst()
            queuedBytes -= message.count
            return message
        }
        if let failure { throw failure }
        guard !stopped else { throw CancellationError() }
        guard pending == nil else { throw CodexProcessError.message("Eine Codex-Antwort wird bereits gelesen.") }
        let id = UUID()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { pending = (id, $0) }
        } onCancel: {
            Task { @MainActor in
                // A late cancellation must never resume the next receive operation.
                guard pending?.id == id else { return }
                pending?.continuation.resume(throwing: CancellationError())
                pending = nil
            }
        }
    }

    /// Close stdin and terminate only this owned child, including when the app disconnects.
    func stop() {
        guard !stopped else { return }
        stopped = true
        output.readabilityHandler = nil
        if process.isRunning {
            process.terminate()
            let process = process
            DispatchQueue.global().asyncAfter(deadline: .now() + 2) {
                if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            }
        }
        let input = input
        Task.detached { try? input.close() }
        pending?.continuation.resume(throwing: CancellationError())
        pending = nil
        messages = []
        queuedBytes = 0
        buffer = Data()
    }

    private func consume(_ data: Data) {
        guard !stopped, failure == nil else { return }
        guard !data.isEmpty else {
            finish(CodexProcessError.message("Der Codex App Server wurde beendet. Prüfe die Installation und die Anmeldung der Codex CLI."))
            return
        }
        // Scan only new bytes. Rescanning the assembled Base64 prefix for each pipe
        // read made large images quadratic in the length of the response.
        var start = data.startIndex
        while start < data.endIndex {
            let end = data[start...].firstIndex(of: 0x0A) ?? data.endIndex
            guard end - start <= maximumMessageSize - buffer.count else {
                finish(CodexProcessError.message("Die Codex-Antwort ist zu groß."))
                return
            }
            buffer.append(data[start..<end])
            guard end < data.endIndex else { return }
            start = end + 1
            guard !buffer.isEmpty else { continue }
            let message = buffer
            buffer = Data()
            if let pending {
                self.pending = nil
                pending.continuation.resume(returning: message)
            } else {
                // A stream of notifications must not fill the helper's memory while
                // the app is busy decoding an image or waiting for the XPC transport.
                guard messages.count < 1024, message.count <= 2 * maximumMessageSize - queuedBytes else {
                    finish(CodexProcessError.message("Zu viele ausstehende Codex-Antworten. Bitte erneut versuchen."))
                    return
                }
                queuedBytes += message.count
                messages.append(message)
            }
        }
    }

    private func finish(_ error: any Error) {
        failure = error
        buffer = Data()
        pending?.continuation.resume(throwing: error)
        pending = nil
    }
}
