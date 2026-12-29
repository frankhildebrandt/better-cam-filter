import Foundation
import Testing
@testable import BetterCamCore

struct RoomLearnerTests {
    private let width = 512, height = 288
    private let clear = [UInt8](repeating: 0, count: 512 * 288)
    private let learner = RoomLearner(RoomLearningSetup(key: UUID(), enabled: true, adaptation: RoomAdaptation()))
    private let wallTile = 7 * RoomAdaptation.columns + 11

    @Test func stableLocalLightPreventsAFalseBoomAndFadesWhenTheLightGoesOut() throws {
        let room = try reference()
        try observe(frame(light: 18), room, times: (0...12).map { Double($0) / 2 })
        #expect(learner.adaptation.offsets[wallTile] == 16)
        let flare = frame(light: 38)
        var difference = RoomDifference()
        let raw = difference.mask(in: flare, reference: room, time: 6.5)
        #expect(raw[119 * width + 184] == 255)
        difference = RoomDifference()
        let corrected = difference.mask(in: flare, reference: room, time: 6.5, learner: learner, held: clear)
        #expect(!corrected.contains(255))
        try observe(frame(), room, times: (14...25).map { Double($0) / 2 })
        #expect(learner.adaptation == RoomAdaptation())
    }

    @Test func rapidFramesPausesAndGapsCannotConfirmTransientShadows() throws {
        let room = try reference()
        let shadow = frame(light: -18)
        try observe(shadow, room, times: [0, 0.04, 0.08, 0.12, 0.5, 1])
        #expect(learner.report.status == .waiting)
        #expect(learner.adaptation == RoomAdaptation())
        learner.enabled = false
        try observe(shadow, room, times: [1.5, 2])
        #expect(learner.report.status == .paused)
        learner.enabled = true
        try observe(shadow, room, times: [2.5, 3, 3.5, 7, 7.5, 8])
        #expect(learner.adaptation == RoomAdaptation())
        try observe(shadow, room, times: [8.5])
        #expect(learner.adaptation.offsets[wallTile] == -2)
        learner.suspend()
        try observe(shadow, room, times: [9, 9.5, 10])
        #expect(learner.adaptation.offsets[wallTile] == -2)
    }

    @Test func uncertainViewAndInvalidTimeBreakAnObservationStreak() throws {
        let room = try reference()
        let lit = frame(light: 16)
        var pixels = lit.rgba
        for p in lit.alpha.indices where p % width >= 352 {
            for c in 0..<3 { pixels[4 * p + c] = 5 }
        }
        let changed = AccessorySamples(rgba: pixels, alpha: lit.alpha, width: width, height: height)
        let score = try #require(RoomDifference.agreement(in: changed, reference: room))
        #expect(score > 0.58 && score < 0.75)
        try observe(lit, room, times: [0, 0.5, 1])
        try observe(changed, room, times: [1.5, 2, 2.5, 3])
        try observe(lit, room, times: [3.5, 4, 4.5, .nan, 5, 5.5, 6])
        #expect(learner.adaptation == RoomAdaptation())
        #expect(learner.report.status == .waiting)
    }

    @Test func aStationaryChairBoomAndHeldPersonStayOutOfLearning() throws {
        let room = try reference()
        let studio = frame(light: 16, gear: true)
        var difference = RoomDifference()
        let first = difference.mask(in: studio, reference: room, time: 0)
        let chair = 139 * width + 332, boom = 120 * width + 184
        #expect(first[chair] == 255 && first[boom] == 255)
        var held = clear
        held[139 * width + 178] = 255
        learner.protectedPixels = clear
        learner.protectedPixels[138 * width + 163] = 255
        try observe(studio, room, times: (0...24).map { Double($0) / 2 }, gear: first, held: held)
        #expect(learner.report.status == .learning)
        for pixel in [chair, boom, 139 * width + 178, 139 * width + 222, 138 * width + 163] {
            let tile = (pixel / width / 16) * RoomAdaptation.columns + pixel % width / 16
            #expect(learner.adaptation.offsets[tile] == 0)
        }
        #expect(learner.adaptation.offsets[wallTile - RoomAdaptation.columns] > 0)
        let final = difference.mask(in: studio, reference: room, time: 12.5, learner: learner, held: held)
        #expect(final[chair] == 255 && final[boom] == 255)
        let gone = difference.mask(in: frame(), reference: room, time: 12.54, learner: learner, held: clear)
        #expect(!gone.contains(255))
    }

    @Test func jitterAndExposureDriftUpdateTheSameReferenceTile() throws {
        let room = try reference()
        let changes = [(4, -3, 25), (-4, 3, -22)]
        for (i, change) in changes.enumerated() {
            let (dx, dy, exposure) = change
            let scene = frame(light: 16, dx: dx, dy: dy, exposure: exposure)
            let alignment = try #require(RoomAlignment(scene, reference: room))
            #expect(alignment.translation.x == dx && alignment.translation.y == dy)
            try observe(scene, room, times: [Double(i), Double(i) + 0.5])
        }
        #expect(learner.adaptation.offsets[wallTile] == 2)
        #expect(learner.adaptation.offsets[wallTile + 1] == 0)
        #expect(learner.adaptation.offsets[wallTile - RoomAdaptation.columns] == 0)
    }

    private func observe(_ scene: AccessorySamples, _ room: RoomReference, times: [Double],
                         gear: [UInt8]? = nil, held: [UInt8]? = nil) throws {
        let alignment = try #require(RoomAlignment(scene, reference: room))
        for time in times {
            learner.observe(scene, reference: room, alignment: alignment,
                            accessories: gear ?? clear, held: held ?? clear, time: time)
        }
    }

    private func reference() throws -> RoomReference {
        try #require(RoomReference(width: width, height: height, rgba: frame().rgba))
    }

    /// A plain wall behind the equipment, with a two-axis pattern above it to measure camera movement.
    private func frame(light: Int = 0, gear: Bool = false, dx: Int = 0, dy: Int = 0, exposure: Int = 0) -> AccessorySamples {
        var rgba = [UInt8](repeating: 255, count: width * height * 4)
        var alpha = clear
        for p in alpha.indices {
            let x = p % width + dx, y = p / width + dy
            var gray = y < 80 ? 80 + (x / 37 + y / 29) % 3 * 50 : 140
            if (208..<304).contains(x), y >= 96 { alpha[p] = 255 }
            let patch = (112..<192).contains(x) && (112..<128).contains(y)
            if patch || (gear && (160..<368).contains(x) && (96..<160).contains(y)) { gray += light }
            if gear && ((x < 193 && (119..<122).contains(y)) || ((311..<366).contains(x) && y >= 20)) {
                gray = 12
            }
            for c in 0..<3 { rgba[4 * p + c] = UInt8(gray + exposure) }
        }
        return AccessorySamples(rgba: rgba, alpha: alpha, width: width, height: height)
    }
}
