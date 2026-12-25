import CoreImage
import CoreMedia
import Darwin
import Foundation
import Testing
@testable import BetterCamCore

/// A stage that reads packets from the feed. All calls block, so tests run them off the main thread.
private final class Stage {
    let descriptor: Int32

    init(_ socket: URL) throws {
        descriptor = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        var patience = timeval(tv_sec: 20, tv_usec: 0)
        setsockopt(descriptor, SOL_SOCKET, SO_RCVTIMEO, &patience, socklen_t(MemoryLayout.size(ofValue: patience)))
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: socket.path.utf8) }
        let status = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(descriptor, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard status == 0 else { throw POSIXError(.ECONNREFUSED) }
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
        try Data().write(to: socket)
        let (feed, _) = try feed()
        #expect(throws: Never.self) { try Stage(socket) }
        feed.stop()
        #expect(!FileManager.default.fileExists(atPath: socket.path))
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
