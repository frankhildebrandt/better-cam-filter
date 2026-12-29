import Foundation
import Testing
@testable import BetterCamCore

struct RoomReferenceTests {
    @Test func stableSamplesAverageNoiseAndDiscardIsolatedSpikes() throws {
        var learner = RoomReferenceLearning()
        for index in 0..<12 {
            let offset = index.isMultiple(of: 2) ? -3 : 3
            let sample = frame(offset: offset, spike: index == 1)
            learner.observe(sample)
            if index == 10 { #expect(learner.reference() == nil) }
        }
        let learned = try #require(learner.reference())
        let baseline = frame()
        #expect(learned.rgba == baseline.rgba)
        let fingerprint = try #require(learned.fingerprint)
        #expect(fingerprint == RoomFingerprint(baseline))
    }

    @Test func smallShiftsAndExposureChangesKeepTheOriginalEdgesSharp() throws {
        var learner = RoomReferenceLearning()
        let baseline = frame(width: 192, height: 108)
        for index in 0..<12 {
            let shift = [0, -1, 1, 0][index % 4]
            let exposure = [0, -24, 24, 0][index % 4]
            learner.observe(frame(width: 192, height: 108, offset: exposure, shift: shift, vertical: -shift))
        }
        let reference = try #require(learner.reference())
        for y in 1..<(baseline.height - 1) {
            let start = (y * baseline.width + 1) * 4
            let end = start + (baseline.width - 2) * 4
            #expect(reference.rgba[start..<end] == baseline.rgba[start..<end])
        }
    }

    @Test func fractionalJitterDoesNotBlendAcrossStrongEdges() throws {
        let clean = frame(width: 128, height: 72)
        var pixels = clean.rgba
        for pixel in clean.alpha.indices where pixel % clean.width < clean.width - 1 {
            for c in 0..<3 {
                let i = pixel * 4 + c
                pixels[i] = UInt8((5 * Int(clean.rgba[i]) + 3 * Int(clean.rgba[i + 4])) / 8)
            }
        }
        let shifted = AccessorySamples(rgba: pixels, alpha: clean.alpha, width: clean.width, height: clean.height)
        var learner = RoomReferenceLearning()
        for i in 0..<12 { learner.observe(i.isMultiple(of: 2) ? clean : shifted) }
        let reference = try #require(learner.reference())
        let edge = (8 * clean.width + 79) * 4
        #expect(reference.rgba[edge] == clean.rgba[edge])
        #expect(reference.rgba[edge + 4] == clean.rgba[edge + 4])
    }

    @Test func aMovingObjectStillRejectsAnOtherwiseStableRoom() {
        let clean = frame()
        var disturbed = clean.rgba
        for pixel in 250..<430 {
            for channel in 0..<3 { disturbed[pixel * 4 + channel] = 0 }
        }
        var learner = RoomReferenceLearning()
        learner.observe(clean)
        learner.observe(AccessorySamples(rgba: disturbed, alpha: clean.alpha, width: clean.width, height: clean.height))
        for _ in 0..<10 { learner.observe(clean) }
        #expect(learner.reference() == nil)
    }

    @Test func onePersonOrCameraMovementInvalidatesTheWholeCapture() {
        let clean = frame()
        let person = frame(personPixels: 30)
        #expect(RoomReferenceLearning.containsPerson(person))
        #expect(!RoomReferenceLearning.containsPerson(frame(personPixels: 2)))
        let invalid = AccessorySamples(rgba: [], alpha: clean.alpha, width: clean.width, height: clean.height)
        for disturbance in [person, frame(shift: 10), frame(width: 36, height: 64), invalid] {
            var learner = RoomReferenceLearning()
            learner.observe(clean)
            learner.observe(disturbance)
            for _ in 0..<12 { learner.observe(clean) }
            #expect(learner.reference() == nil)
        }
    }

    @Test func fullCameraReferenceRoundTripsAsPackedOpaqueRGB() throws {
        let sample = frame(width: 512, height: 288)
        var learner = RoomReferenceLearning()
        for _ in 0..<12 { learner.observe(sample) }
        let reference = try #require(learner.reference())
        #expect(reference.rgba == sample.rgba)
        let data = try JSONEncoder().encode(reference)
        #expect(data.count < 650_000)
        #expect(try JSONDecoder().decode(RoomReference.self, from: data) == reference)
    }

    @Test func invalidDimensionsAlphaAndPixelCountsAreRejected() throws {
        #expect(RoomReference(width: Int.max, height: 2, rgba: []) == nil)
        #expect(RoomReference(width: 1, height: 513, rgba: Array(repeating: 255, count: 513 * 4)) == nil)
        #expect(RoomReference(width: 1, height: 1, rgba: [15, 20, 25, 0]) == nil)
        #expect(RoomReference(width: 2, height: 2, rgba: [1, 2, 3, 255]) == nil)
        for width in [0, Int.max, 513, 2] {
            let document: [String: Any] = ["width": width, "height": 1, "rgb": "AQID"]
            let data = try JSONSerialization.data(withJSONObject: document)
            #expect(throws: DecodingError.self) { try JSONDecoder().decode(RoomReference.self, from: data) }
        }
    }

    private func frame(width: Int = 64, height: Int = 36, offset: Int = 0, shift: Int = 0, vertical: Int = 0,
                       personPixels: Int = 0, spike: Bool = false) -> AccessorySamples {
        var rgba = [UInt8](repeating: 255, count: width * height * 4)
        var alpha = [UInt8](repeating: 0, count: width * height)
        for pixel in alpha.indices {
            let x = max(0, pixel % width + shift) * 64 / width
            let y = max(0, pixel / width + vertical) * 36 / height
            let color = 30 + ((x / 8 + 3 * (y / 8)) % 5) * 40 + offset
            for c in 0..<3 { rgba[pixel * 4 + c] = UInt8(color + 5 * c) }
            if pixel < personPixels { alpha[pixel] = 255 }
        }
        if spike { rgba[0] = 255 }
        return AccessorySamples(rgba: rgba, alpha: alpha, width: width, height: height)
    }
}
