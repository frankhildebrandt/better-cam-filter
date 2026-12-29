import CoreMedia
import CoreVideo
import Testing
@testable import BetterCamCore

struct VideoBuffersTests {
    @Test(arguments: OutputResolution.allCases) func selectedResolutionReachesPixelAndSampleBuffers(_ resolution: OutputResolution) throws {
        let configuration = OutputConfiguration(resolution: resolution, frameRate: 25)
        let pool = try VideoBuffers.makePool(configuration: configuration)
        let buffer = try VideoBuffers.makePixelBuffer(from: pool)
        let time = CMTime(value: 321, timescale: 100)
        let sample = try VideoBuffers.makeSampleBuffer(buffer, at: time, duration: configuration.frameDuration)
        let format = try #require(sample.formatDescription)
        #expect(CVPixelBufferGetWidth(buffer) == resolution.width)
        #expect(CVPixelBufferGetHeight(buffer) == resolution.height)
        #expect(CMVideoFormatDescriptionGetDimensions(format).width == resolution.width)
        #expect(CMVideoFormatDescriptionGetDimensions(format).height == resolution.height)
        #expect(sample.duration == CMTime(value: 1, timescale: 25))
        #expect(sample.presentationTimeStamp == time)
    }

    @Test func outputConfigurationPersistsAndRejectsInvalidCadence() throws {
        let original = OutputConfiguration(resolution: .uhd2160, frameRate: 60)
        let decoded = try JSONDecoder().decode(OutputConfiguration.self, from: JSONEncoder().encode(original))
        #expect(decoded == original)
        #expect(OutputConfiguration(frameRate: 0).sanitized.frameRate == 30)
        #expect(OutputConfiguration(frameRate: -1).frameDuration == CMTime(value: 1, timescale: 30))
    }

    @Test(arguments: OutputConfiguration.frameRates) func selectedFrameRateReachesSampleTiming(_ frameRate: Int32) throws {
        let configuration = OutputConfiguration(resolution: .hd720, frameRate: frameRate)
        let buffer = try VideoBuffers.makePixelBuffer(from: VideoBuffers.makePool(configuration: configuration))
        let sample = try VideoBuffers.makeSampleBuffer(buffer, at: .zero, duration: configuration.frameDuration)
        #expect(sample.duration == CMTime(value: 1, timescale: frameRate))
    }

    @Test func outputHasNegotiatedFormatAndHostTimestamp() throws {
        let pool = try VideoBuffers.makePool()
        let buffer = try VideoBuffers.makePixelBuffer(from: pool)
        let time = CMTime(value: 123_456, timescale: 1000)
        let sample = try VideoBuffers.makeSampleBuffer(buffer, at: time)
        let format = try #require(sample.formatDescription)
        #expect(CMVideoFormatDescriptionGetDimensions(format).width == 1920)
        #expect(CMVideoFormatDescriptionGetDimensions(format).height == 1080)
        #expect(CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_32BGRA)
        #expect(CVPixelBufferGetIOSurface(buffer) != nil)
        #expect(sample.presentationTimeStamp == time)
        #expect(sample.duration == CMTime(value: 1, timescale: 30))
    }

    @Test func poolBoundsOutstandingFrames() throws {
        let pool = try VideoBuffers.makePool()
        var held = [CVPixelBuffer]()
        for _ in 0..<8 { held.append(try VideoBuffers.makePixelBuffer(from: pool)) }
        #expect(throws: (any Error).self) { try VideoBuffers.makePixelBuffer(from: pool) }
        #expect(held.count == 8)
    }

    @Test func repeatingAnInputFrameOnlyScalesItOncePerOutputSize() throws {
        let input = OutputConfiguration(resolution: .fullHD1080, frameRate: 15)
        let output = OutputConfiguration(resolution: .hd720, frameRate: 60)
        let inputPool = try VideoBuffers.makePool(configuration: input)
        let outputPool = try VideoBuffers.makePool(configuration: output)
        let first = try VideoBuffers.makePixelBuffer(from: inputPool)
        let second = try VideoBuffers.makePixelBuffer(from: inputPool)
        var frames = LatestCameraFrame()
        var resizeCount = 0
        func resize(_ buffer: CVPixelBuffer) throws -> CVPixelBuffer {
            resizeCount += 1
            return try VideoBuffers.makePixelBuffer(from: outputPool)
        }

        frames.receive(first, for: input, at: 1)
        let direct = try frames.image(for: input, at: 1, resize: resize)
        #expect(direct === first)
        #expect(resizeCount == 0)
        let scaled = try frames.image(for: output, at: 1, resize: resize)
        let repeated = try frames.image(for: output, at: 1.02, resize: resize)
        #expect(scaled === repeated)
        #expect(resizeCount == 1)

        frames.receive(second, for: input, at: 1.07)
        let next = try frames.image(for: output, at: 1.08, resize: resize)
        #expect(next !== scaled)
        #expect(resizeCount == 2)
    }

    @Test func invalidFramesAndRepeatedReadsCannotExtendTheBlackoutDeadline() throws {
        let input = OutputConfiguration(resolution: .hd720)
        let frame = try VideoBuffers.makePixelBuffer(from: VideoBuffers.makePool(configuration: input))
        let wrongSize = try VideoBuffers.makePixelBuffer(from: VideoBuffers.makePool(width: 8, height: 8))
        var frames = LatestCameraFrame()
        frames.receive(frame, for: input, at: 5)
        frames.receive(wrongSize, for: input, at: 5.4)
        let live = frames.image(for: input, at: 5.499) { $0 }
        #expect(live === frame)
        #expect(frames.image(for: input, at: 5.5) { $0 } == nil)
        frames.receive(frame, for: input, at: 6)
        let resumed = frames.image(for: input, at: 6) { $0 }
        #expect(resumed === frame)
    }
}
