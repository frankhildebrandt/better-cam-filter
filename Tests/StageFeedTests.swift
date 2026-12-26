import CoreImage
import CoreMedia
import Darwin
import Foundation
import Testing
@testable import BetterCamCore

private func withAddress(of socket: URL, _ operation: (UnsafePointer<sockaddr>, socklen_t) -> Int32) -> Int32 {
    var address = sockaddr_un()
    address.sun_family = sa_family_t(AF_UNIX)
    withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: socket.path.utf8) }
    return withUnsafePointer(to: &address) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
            operation($0, socklen_t(MemoryLayout<sockaddr_un>.size))
        }
    }
}

/// A stage that reads packets from the feed. All calls block, so tests run them off the main thread.
private final class Stage {
    let descriptor: Int32

    init(_ socket: URL) throws {
        let descriptor = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard descriptor >= 0 else { throw POSIXError(.EMFILE) }
        var patience = timeval(tv_sec: 20, tv_usec: 0)
        setsockopt(descriptor, SOL_SOCKET, SO_RCVTIMEO, &patience, socklen_t(MemoryLayout.size(ofValue: patience)))
        let status = withAddress(of: socket) { Darwin.connect(descriptor, $0, $1) }
        guard status == 0 else {
            Darwin.close(descriptor)
            throw POSIXError(.ECONNREFUSED)
        }
        self.descriptor = descriptor
    }

    private func read(_ count: Int) -> Data? {
        var data = Data()
        var bytes = [UInt8](repeating: 0, count: 65_536)
        while data.count < count {
            let received = Darwin.read(descriptor, &bytes, min(bytes.count, count - data.count))
            guard received > 0 else { return nil }
            data.append(contentsOf: bytes.prefix(received))
        }
        return data
    }

    /// Nil when the feed has closed the connection.
    func packet() -> (kind: UInt8, payload: Data)? {
        guard let head = read(5) else { return nil }
        let length = head.prefix(4).reduce(0) { $0 << 8 | Int($1) }
        return read(length).map { (head[4], $0) }
    }

    deinit { Darwin.close(descriptor) }
}

@Suite(.serialized) struct StageFeedTests {
    private let context = CIContext(options: [.cacheIntermediates: false])
    private let socket = URL(filePath: "/tmp/bettercam-\(UUID().uuidString.prefix(8)).sock")

    private func feed(accepting isAccepted: Bool = true) throws -> (StageFeed, AsyncStream<Bool>.Iterator) {
        let (changes, continuation) = AsyncStream<Bool>.makeStream()
        let feed = StageFeed(accepts: { _ in isAccepted }, onChange: { continuation.yield($0) })
        try feed.start(at: socket)
        return (feed, changes.makeAsyncIterator())
    }

    /// Send the red picture with this number.
    private func send(_ index: Int, to feed: StageFeed) throws {
        let picture = CIImage(color: .red).cropped(to: StagePicture.half)
        let mask = CIImage(color: .white).cropped(to: StagePicture.half)
        try feed.send(picture, mask: mask, at: CMTime(value: Int64(index), timescale: 30), using: context)
    }

    @Test func aStageReceivesTheSetupThenAKeyFrameThenChanges() async throws {
        var (feed, changes) = try feed()
        defer { feed.stop() }
        let stage = try Stage(socket)
        #expect(await changes.next() == true)
        // The feed skips frames while two are on their way, so a slow encoder needs one at a time.
        let packets = try [2, 1, 1].enumerated().flatMap { index, count in
            try send(index, to: feed)
            return try (0..<count).map { _ in try #require(stage.packet()) }
        }
        #expect(packets.map(\.kind) == [2, 1, 0, 0])
        #expect(packets[0].payload.first == 1) // The version of an avcC record.
        #expect(packets.allSatisfy { !$0.payload.isEmpty })
    }

    @Test func privacyRevokesPendingPacketsAndResumesWithAKeyFrame() async throws {
        var (feed, changes) = try feed()
        defer { feed.stop() }
        let stage = try Stage(socket)
        #expect(await changes.next() == true)
        let output = PrivacyOutputGate()
        output.setPolicy(PrivacyPolicy(delay: .short, revision: 1))
        let original = output.beginFrame(.present, revision: 1)
        let picture = CIImage(color: .red).cropped(to: StagePicture.half)
        let blank = CIImage(color: .black).cropped(to: StagePicture.half)
        try feed.send(picture, mask: picture, at: .zero, using: context, permit: original)
        #expect(stage.packet()?.kind == 2)
        #expect(stage.packet()?.kind == 1)
        let away = output.beginFrame(.away, revision: 1)
        try feed.send(picture, mask: picture, at: CMTime(value: 1, timescale: 30), using: context, permit: original)
        try feed.send(blank, mask: blank, at: CMTime(value: 2, timescale: 30), using: context, permit: away)
        #expect(stage.packet()?.kind == 1)
        let resumed = output.beginFrame(.present, revision: 1)
        try feed.send(picture, mask: picture, at: CMTime(value: 3, timescale: 30), using: context, permit: resumed)
        #expect(stage.packet()?.kind == 1)
    }

    @Test func revokedSocketWriteIsSkippedWithoutLosingTheNextPacket() throws {
        var pair: [Int32] = [-1, -1]
        try #require(socketpair(AF_UNIX, SOCK_STREAM, 0, &pair) == 0)
        defer { Darwin.close(pair[1]) }
        let queue = DispatchQueue(label: "test.privacy")
        let connection = StageConnection(pair[0], queue: queue) {}
        defer { connection.close() }
        let gate = PrivacyOutputGate()
        let old = gate.beginFrame(.off, revision: 0)
        gate.setPolicy(PrivacyPolicy(delay: .immediate, revision: 1))
        let current = gate.beginFrame(.away, revision: 1)
        let first = queue.sync { connection.write(Data([1, 2, 3]), permit: old) }
        let second = queue.sync { connection.write(Data([4]), permit: current) }
        #expect(!first && second)
        var byte: UInt8 = 0
        #expect(Darwin.recv(pair[1], &byte, 1, MSG_DONTWAIT) == 1)
        #expect(byte == 4)
    }

    @Test func theFeedTellsWhenTheStageHasGone() async throws {
        var (feed, changes) = try feed()
        defer { feed.stop() }
        var stage: Stage? = try Stage(socket)
        #expect(await changes.next() == true)
        stage = nil
        #expect(await changes.next() == false)
        #expect(stage == nil)
    }

    @Test func aNewerStageReplacesTheLastOneAndStartsWithItsOwnKeyFrame() async throws {
        var (feed, changes) = try feed()
        defer { feed.stop() }
        let first = try Stage(socket)
        #expect(await changes.next() == true)
        let second = try Stage(socket)
        #expect(await changes.next() == true)
        #expect(first.packet() == nil)
        try send(0, to: feed)
        #expect(second.packet()?.kind == 2)
        #expect(second.packet()?.kind == 1)
    }

    @Test func anUnknownProcessSeesNothingAndDoesNotStartTheCamera() async throws {
        let (feed, _) = try feed(accepting: false)
        let stage = try Stage(socket)
        #expect(stage.packet() == nil)
        feed.stop()
        #expect(!StageAuthorization().allows(socket: stage.descriptor))
    }

    /// The stage does not read, so its socket fills up. The composition queue must never wait for it.
    @Test func aStalledStageNeverBlocksTheCamera() async throws {
        var (feed, changes) = try feed()
        defer { feed.stop() }
        let stage = try Stage(socket)
        #expect(await changes.next() == true)
        let noise = CIFilter(name: "CIRandomGenerator")!.outputImage!.cropped(to: StagePicture.half)
        let mask = CIImage(color: .white).cropped(to: StagePicture.half)
        var slowest = Duration.zero
        for index in 0..<40 {
            let duration = try ContinuousClock().measure {
                try feed.send(noise, mask: mask, at: CMTime(value: Int64(index), timescale: 30), using: context)
            }
            if index > 0 { slowest = max(slowest, duration) }
            usleep(10_000)
        }
        #expect(slowest < .milliseconds(500))
        withExtendedLifetime(stage) {}
    }

    @Test func aStaleSocketOfAnEarlierRunIsReplaced() throws {
        // Leave behind a real bound socket, as after a process was killed.
        let descriptor = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        try #require(descriptor >= 0)
        let result = withAddress(of: socket) { Darwin.bind(descriptor, $0, $1) }
        Darwin.close(descriptor)
        try #require(result == 0)
        let (feed, _) = try feed()
        #expect(throws: Never.self) { try Stage(socket) }
        feed.stop()
        #expect(!FileManager.default.fileExists(atPath: socket.path))
    }

    @Test func repeatedStartKeepsTheSocketReachable() async throws {
        let (changes, continuation) = AsyncStream<Bool>.makeStream()
        var iterator = changes.makeAsyncIterator()
        let server = StageServer(queue: DispatchQueue(label: "test.stage"), accepts: { _ in true },
                                 onChange: { continuation.yield($0) }, makeClient: { _ in UUID() })
        defer { server.stop() }
        try server.start(at: socket)
        try server.start(at: socket)
        let first = try Stage(socket)
        #expect(await iterator.next() == true)
        let client = try #require(server.client)
        server.stop()
        #expect(server.client == nil)
        server.stop()
        try server.start(at: socket)
        let second = try Stage(socket)
        defer { withExtendedLifetime(second) {} }
        #expect(await iterator.next() == false)
        #expect(await iterator.next() == true)
        #expect(try #require(server.client) != client)
        #expect(first.packet() == nil)
    }

    @Test func aSecondServerCannotTakeOverALiveSocket() throws {
        let (original, _) = try feed()
        defer { original.stop() }
        #expect(throws: POSIXError(.EADDRINUSE)) { try feed() }
        _ = try Stage(socket)
    }

    @Test func unexpectedInputEndsTheOneWayStream() async throws {
        var (feed, changes) = try feed()
        defer { feed.stop() }
        let stage = try Stage(socket)
        #expect(await changes.next() == true)
        var byte: UInt8 = 1
        try #require(Darwin.write(stage.descriptor, &byte, 1) == 1)
        var pending = pollfd(fd: stage.descriptor, events: Int16(POLLIN), revents: 0)
        try #require(Darwin.poll(&pending, 1, 2_000) > 0)
        #expect(stage.packet() == nil)
        #expect(await changes.next() == false)
    }

    @Test func releasingAConnectionClosesItsDescriptorEvenWhenThePeerRemainsOpen() throws {
        var pair: [Int32] = [-1, -1]
        try #require(socketpair(AF_UNIX, SOCK_STREAM, 0, &pair) == 0)
        defer { Darwin.close(pair[1]) }
        let ended = DispatchSemaphore(value: 0)
        _ = StageConnection(pair[0], queue: DispatchQueue(label: "test.connection")) { ended.signal() }
        try #require(ended.wait(timeout: .now() + 2) == .success)
        var byte: UInt8 = 0
        #expect(Darwin.recv(pair[1], &byte, 1, MSG_DONTWAIT) == 0)
    }

    @Test func startupDoesNotEraseAnUnrelatedFile() throws {
        let original = Data("unrelated".utf8)
        try original.write(to: socket)
        defer { try? FileManager.default.removeItem(at: socket) }
        #expect(throws: POSIXError.self) { try feed() }
        #expect(try Data(contentsOf: socket) == original)
    }

    @Test func shutdownDoesNotRemoveAReplacementAtTheSamePath() throws {
        let (feed, _) = try feed()
        defer { try? FileManager.default.removeItem(at: socket) }
        try FileManager.default.removeItem(at: socket)
        let original = Data("replacement".utf8)
        try original.write(to: socket)
        feed.stop()
        #expect(try Data(contentsOf: socket) == original)
    }

    @Test func aFigureThatFollowsTheFaceStartsTheCameraAndSeesNoRoom() async throws {
        let (changes, continuation) = AsyncStream<Bool>.makeStream()
        var iterator = changes.makeAsyncIterator()
        let face = FaceFeed(accepts: { _ in true }, onChange: { continuation.yield($0) })
        try face.start(at: socket)
        let figure = try Stage(socket)
        #expect(await iterator.next() == true)
        let room = try VideoBuffers.makePixelBuffer(from: VideoBuffers.makePool(width: 640, height: 360))
        for index in 0..<40 {
            face.read(room, at: Double(index) / 30)
            usleep(5_000)
        }
        face.stop()
        #expect(await iterator.next() == false)
        #expect(figure.packet() == nil, "nobody was in the picture, so nothing was sent")
    }
}
