import CoreImage
import CoreMedia
import CoreVideo
import Darwin
import Foundation
import Testing
@testable import BetterCamCore

@Suite struct StagePacketParserTests {
    private let packets: [StagePacket] = [.setup(Data([1, 2])), .frame(Data([3, 4, 5]), isKey: true), .frame(Data(), isKey: false)]

    @Test func packetsArriveHoweverTheBytesAreDivided() throws {
        let bytes = packets.map(\.encoded).reduce(Data(), +)
        for size in 1...bytes.count {
            var parser = StagePacketParser()
            var received: [StagePacket] = []
            for start in stride(from: 0, to: bytes.count, by: size) {
                let next = parser.read(bytes[start..<min(start + size, bytes.count)])
                received += try #require(next)
            }
            #expect(received == packets)
        }
    }

    @Test func bytesThatNoStageSendsEndTheStream() {
        var unknown = StagePacketParser(), endless = StagePacketParser()
        let answers = [unknown.read(Data([0, 0, 0, 0, 9])), endless.read(Data([255, 255, 255, 255, 0]))]
        #expect(answers == [nil, nil])
    }
}

@Suite(.serialized, .timeLimit(.minutes(1))) struct StageReceiverTests {
    private let socket = URL(filePath: "/tmp/bettercam-\(UUID().uuidString.prefix(8)).sock")

    /// A receiver whose pictures arrive as the blue, green and red of their middle, until the stage is disconnected.
    private func receiver(accepting isAccepted: Bool = true) throws -> (StageReceiver, AsyncStream<[Int]>.Iterator) {
        let (colors, continuation) = AsyncStream<[Int]>.makeStream()
        let receiver = StageReceiver(queue: DispatchQueue(label: "test.receiver"), frameRate: 30, accepts: { _ in isAccepted },
                                     onPicture: { continuation.yield(Self.middle(of: $0)) },
                                     onChange: { if !$0 { continuation.finish() } })
        try receiver.start(at: socket)
        return (receiver, colors.makeAsyncIterator())
    }

    private static func middle(of buffer: CVPixelBuffer) -> [Int] {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        let row = CVPixelBufferGetBaseAddress(buffer)! + CVPixelBufferGetHeight(buffer) / 2 * CVPixelBufferGetBytesPerRow(buffer)
        return (0..<3).map { Int(row.load(fromByteOffset: CVPixelBufferGetWidth(buffer) / 2 * 4 + $0, as: UInt8.self)) }
    }

    private func connect() throws -> Int32 {
        let descriptor = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: socket.path.utf8) }
        let status = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(descriptor, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        try #require(status == 0)
        return descriptor
    }

    private func encoded(_ color: CIColor) async throws -> EncodedStageFrame {
        let pool = try VideoBuffers.makePool(width: Int(StagePicture.bounds.width), height: Int(StagePicture.bounds.height))
        let buffer = try VideoBuffers.makePixelBuffer(from: pool)
        CIContext().render(CIImage(color: color).cropped(to: StagePicture.bounds), to: buffer, bounds: StagePicture.bounds,
                           colorSpace: StagePicture.colorSpace)
        let encoder = try StageEncoder()
        let frame = await withCheckedContinuation { reply in
            encoder.encode(buffer, at: .zero, forceKeyFrame: true) { reply.resume(returning: $0) }
        }
        withExtendedLifetime(encoder) {}
        return try #require(frame)
    }

    @Test func aPictureIsThereAsSoonAsItIsDecoded() async throws {
        let frame = try await encoded(.red), decoder = StageDecoder()
        try decoder.configure(frame.setup)
        let picture = try #require(try decoder.decode(frame.data))
        #expect(CVPixelBufferGetWidth(picture) == Int(StagePicture.bounds.width))
        #expect(Self.middle(of: picture)[2] > 215)
    }

    @Test func theStageLearnsThePaceAndItsPicturesArrive() async throws {
        var (receiver, colors) = try receiver()
        defer { receiver.stop() }
        let stage = try connect()
        defer { Darwin.close(stage) }
        var pace: UInt8 = 0
        #expect(Darwin.read(stage, &pace, 1) == 1 && pace == 30)
        let frame = try await encoded(.red)
        let bytes = StagePacket.setup(frame.setup).encoded + StagePacket.frame(frame.data, isKey: true).encoded
        #expect(bytes.withUnsafeBytes { Darwin.write(stage, $0.baseAddress, $0.count) } == bytes.count)
        let color = try #require(await colors.next())
        #expect(color[0] < 40 && color[1] < 40 && color[2] > 215)
    }

    @Test func aDamagedPictureEndsTheConnection() async throws {
        let (receiver, _) = try receiver()
        defer { receiver.stop() }
        let stage = try connect()
        defer { Darwin.close(stage) }
        var byte: UInt8 = 0
        #expect(Darwin.read(stage, &byte, 1) == 1)
        let bytes = StagePacket.frame(Data([1, 2, 3]), isKey: true).encoded
        _ = bytes.withUnsafeBytes { Darwin.write(stage, $0.baseAddress, $0.count) }
        #expect(Darwin.read(stage, &byte, 1) == 0)
    }

    @Test func anUnknownProcessCannotBecomeTheCamera() throws {
        let (receiver, _) = try receiver(accepting: false)
        defer { receiver.stop() }
        let stage = try connect()
        defer { Darwin.close(stage) }
        var byte: UInt8 = 0
        #expect(Darwin.read(stage, &byte, 1) <= 0)
    }

    @Test func withoutDemandThereIsNoSocket() throws {
        let (receiver, _) = try receiver()
        receiver.stop()
        #expect(!FileManager.default.fileExists(atPath: socket.path))
    }
}
