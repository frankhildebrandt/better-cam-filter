import Foundation
import Testing
@testable import BetterCamCore

struct RoomRecognitionTests {
    private let width = 64, height = 36

    @Test func confirmsAViewAcrossTimeThenSwitchesAfterASustainedChange() throws {
        let a = scene(), b = scene(inverted: true)
        let front = try profile("Frontal", a), side = try profile("Seitlich", b)
        let profiles = [front, side]
        var detector = RoomRecognition()
        for time in [0, 0.01, 0.02, 0.49, 0.5, 0.99] {
            detector.observe(a, time: time, profiles: profiles)
            #expect(detector.active == nil)
        }
        detector.observe(a, time: 1, profiles: profiles)
        #expect(detector.status == .matched(front.id))
        #expect(detector.confirmedForLearning)
        for time in [1.5, 2, 3, 3.5] {
            detector.observe(b, time: time, profiles: profiles)
            #expect(detector.active == front)
            #expect(!detector.confirmedForLearning)
            if time == 2 { detector.observe(a, time: 2.5, profiles: profiles) }
        }
        detector.observe(b, time: 4, profiles: profiles)
        #expect(detector.status == .matched(side.id))
        #expect(detector.confirmedForLearning)
    }

    @Test func repeatedOcclusionOrAGapReturnsToPersonOnly() throws {
        let a = scene(), hidden = scene(occluded: true)
        let front = try profile("Frontal", a)
        var detector = RoomRecognition()
        for i in 0...2 { detector.observe(a, time: Double(i) / 2, profiles: [front]) }
        detector.observe(hidden, time: 1.5, profiles: [front])
        #expect(detector.active == front)
        for i in 4...5 { detector.observe(hidden, time: Double(i) / 2, profiles: [front]) }
        #expect(detector.status == .unknown && detector.active == nil)
        for i in 6...8 { detector.observe(a, time: Double(i) / 2, profiles: [front]) }
        #expect(detector.active == front)
        detector.observe(a, time: 7, profiles: [front])
        #expect(detector.active == nil && detector.status == .searching)
        detector.observe(a, time: 1, profiles: [front])
        detector.observe(a, time: 1.5, profiles: [front])
        #expect(detector.active == nil)
    }

    @Test func similarProfilesNeverWinDueToOrdering() throws {
        let a = scene()
        let left = try profile("A", a), right = try profile("B", a)
        var detector = RoomRecognition()
        for i in 0..<8 {
            detector.observe(a, time: Double(i) / 2, profiles: i.isMultiple(of: 2) ? [left, right] : [right, left])
        }
        #expect(detector.status == .ambiguous)
        #expect(detector.active == nil)
    }

    @Test func movingFurnitureDoesNotChangeTheRoomIdentity() throws {
        let empty = scene()
        let reference = try #require(RoomReference(width: width, height: height, rgba: empty.rgba))
        let studio = RoomProfile(cameraID: "camera", name: "Studio", reference: reference)
        let other = try profile("Anderer Blickwinkel", scene(inverted: true))
        var detector = RoomRecognition()
        for index in 0..<10 {
            var rgba = empty.rgba
            var alpha = empty.alpha
            let seat = index.isMultiple(of: 2) ? 18..<25 : 38..<45
            for pixel in alpha.indices {
                let x = pixel % width, y = pixel / width
                if (25..<38).contains(x) && y > 7 { alpha[pixel] = 255 }
                if (seat.contains(x) && y > 4) || (x < 25 && y == 14 + index) {
                    for c in 0..<3 { rgba[pixel * 4 + c] = 8 }
                }
            }
            let frame = AccessorySamples(rgba: rgba, alpha: alpha, width: width, height: height)
            detector.observe(frame, time: Double(index) / 2, profiles: [studio, other])
            if index >= 2 { #expect(detector.active == studio) }
        }
    }

    private func profile(_ name: String, _ frame: AccessorySamples) throws -> RoomProfile {
        let view = try #require(RoomFingerprint(frame))
        return RoomProfile(cameraID: "camera", name: name, fingerprint: view)
    }

    private func scene(inverted: Bool = false, occluded: Bool = false) -> AccessorySamples {
        let alpha = [UInt8](repeating: occluded ? 255 : 0, count: width * height)
        var rgba = [UInt8](repeating: 255, count: width * height * 4)
        for pixel in alpha.indices {
            let x = pixel % width, y = pixel / width
            let shade = UInt8(30 + (x / 8 + 3 * (y / 8)) % 5 * 40)
            for channel in 0..<3 { rgba[pixel * 4 + channel] = inverted ? 255 - shade : shade }
        }
        return AccessorySamples(rgba: rgba, alpha: alpha, width: width, height: height)
    }
}
