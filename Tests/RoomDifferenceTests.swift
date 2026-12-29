import Foundation
import Testing
@testable import BetterCamCore

struct RoomDifferenceTests {
    private let width = 160, height = 90
    private var person: [Int] { block(64..<94, 16..<90) }
    private var chair: [Int] { block(97..<119, 2..<90) }
    private var arm: [Int] { (0..<61).map { (19 + $0 / 2) * width + $0 } }

    @Test func rotatingHighBackAndMovingColoredRailsLeaveNoFixedCutout() throws {
        let empty = try reference()
        var filter = RoomDifference()
        let rails = arm + arm.map { $0 + 4 * width }
        let first = sample(empty, objects: chair + rails)
        let output = filter.mask(in: first, reference: empty, time: 0)
        #expect(output == mask(chair + rails))
        let rotated = (6..<90).flatMap { y in
            (40..<59).map { x in y * width + x - (89 - y) / 14 }
        }
        let raised = arm.map { $0 - 13 * width }
        let second = sample(empty, objects: rotated + raised)
        #expect(filter.mask(in: second, reference: empty, time: 0.04) == mask(rotated + raised))
        #expect(filter.mask(in: sample(empty), reference: empty, time: 0.08) == mask([]))
    }

    @Test func linkedPiecesKeepRealGapsAndRejectUnrelatedMotion() throws {
        let empty = try reference()
        let attached = block(36..<62, 51..<53)
        let detached = block(12..<34, 51..<53)
        let screen = block(114..<153, 10..<39)
        let curtain = block(0..<8, 0..<90)
        let frame = sample(empty, objects: attached + detached + screen + curtain)
        var filter = RoomDifference()
        #expect(filter.mask(in: frame, reference: empty, time: 0) == mask(attached + detached))
    }

    @Test func onlyThinSideBoomPointingAtPersonCanBridgeALargerGap() throws {
        let empty = try reference()
        let left = (0..<42).map { (13 + $0 / 2) * width + $0 }
        let right = block(116..<160, 27..<29)
        let shelf = block(0..<42, 3..<6)
        let screen = block(116..<160, 49..<68)
        let loose = block(9..<42, 66..<68)
        var filter = RoomDifference()
        let frame = sample(empty, objects: left + right + shelf + screen + loose)
        #expect(filter.mask(in: frame, reference: empty, time: 0) == mask(left + right))
    }

    @Test func exposureGainWhiteBalanceAndSensorNoiseDoNotPromoteTheRoom() throws {
        let empty = try reference { x, y in 68 + ((x / 12 + y / 8) % 5) * 33 }
        var pixels = empty.rgba
        for p in 0..<(width * height) {
            let old = Int(pixels[p * 4]), noise = p % 7 - 3
            pixels[p * 4] = UInt8(old * 119 / 100 - 12 + noise)
            pixels[p * 4 + 1] = UInt8(old * 83 / 100 + 9 - noise)
            pixels[p * 4 + 2] = UInt8(old + 22 + noise)
        }
        var filter = RoomDifference()
        let changed = sample(empty, objects: chair + arm, pixels: pixels)
        let score = try #require(RoomDifference.agreement(in: changed, reference: empty))
        #expect(score > 0.70 && score < 0.95)
        #expect(filter.mask(in: changed, reference: empty, time: 0) == mask(chair + arm))
        let clear = sample(empty, pixels: pixels)
        #expect(RoomDifference.agreement(in: clear, reference: empty) == 1)
        #expect(filter.mask(in: clear, reference: empty, time: 0.04) == mask([]))
    }

    @Test func unsupportedPersonFringesAreNotPartOfAnAttachedBoom() throws {
        let empty = try reference()
        let outer = block(62..<96, 14..<90)
        let soft = block(63..<95, 15..<90)
        let frame = sample(empty, objects: outer + arm, soft: soft)
        var filter = RoomDifference()
        let output = filter.mask(in: frame, reference: empty, time: 0)
        #expect(arm.allSatisfy { output[$0] == 255 })
        #expect(output[30 * width + 62] == 0)
        #expect(output[14 * width + 71] == 0)
        #expect(output[44 * width + 95] == 0)
    }

    @Test func thresholdHysteresisNeverOutlivesAnObjectOrATimeGap() throws {
        let empty = try reference()
        let strong = sample(empty, objects: arm, color: [141, 182, 182])
        let faint = sample(empty, objects: arm, color: [155, 182, 182])
        var filter = RoomDifference()
        #expect(filter.mask(in: faint, reference: empty, time: 0) == mask([]))
        #expect(filter.mask(in: strong, reference: empty, time: 0.04) == mask(arm))
        #expect(filter.mask(in: faint, reference: empty, time: 0.08) == mask(arm))
        #expect(filter.mask(in: faint, reference: empty, time: 0.8) == mask([]))
        _ = filter.mask(in: strong, reference: empty, time: 0.84)
        #expect(filter.mask(in: sample(empty), reference: empty, time: 0.88) == mask([]))
        #expect(filter.mask(in: faint, reference: empty, time: 0.92) == mask([]))
    }

    @Test func slightCameraMovementKeepsGearAndDoesNotExposeWallEdges() throws {
        let empty = try reference { x, _ in x % 32 < 6 ? 59 : 191 }
        let moved = try reference { x, _ in (x + 1) % 32 < 6 ? 59 : 191 }
        let frame = sample(moved, objects: chair + arm)
        var filter = RoomDifference()
        let agreement = try #require(RoomDifference.agreement(in: frame, reference: empty))
        #expect(agreement > 0.75)
        #expect(filter.mask(in: frame, reference: empty, time: 0) == mask(chair + arm))
    }

    @Test func aNewBorderStripCannotHideASideBoomOrJoinItsMask() throws {
        let empty = try reference { x, _ in x % 32 < 6 ? 59 : 191 }
        let moved = try reference { x, _ in (x + 31) % 32 < 6 ? 59 : 191 }
        let boom = block(0..<42, 39..<42)
        let fringe = block(1..<2, 18..<72)
        let frame = sample(moved, objects: boom + fringe)
        var filter = RoomDifference()
        let result = filter.mask(in: frame, reference: empty, time: 0)
        #expect(block(1..<42, 39..<42).allSatisfy { result[$0] == 255 })
        #expect(block(0..<1, 0..<90).allSatisfy { result[$0] == 0 })
        #expect(result.count { $0 != 0 } <= 41 * 3 + 2)
    }

    @Test func weakBoomContrastFollowsCameraMotionUntilTheBoomLeaves() throws {
        let empty = try reference { _, y in y < 30 && y % 10 < 4 ? 70 : 182 }
        let moved = try reference { _, y in y < 29 && (y + 1) % 10 < 4 ? 70 : 182 }
        let initial = block(0..<61, 56..<57)
        let shifted = block(0..<61, 55..<56)
        var filter = RoomDifference()
        let first = sample(empty, objects: initial)
        let next = sample(moved, objects: shifted, color: [155, 182, 182])
        #expect(filter.mask(in: first, reference: empty, time: 0) == mask(initial))
        #expect(filter.mask(in: next, reference: empty, time: 0.04) == mask(shifted))
        #expect(filter.mask(in: sample(moved), reference: empty, time: 0.08) == mask([]))
    }

    @Test func changingSideLightDoesNotBecomePartOfTheMask() throws {
        let empty = try reference { _, _ in 135 }
        var filter = RoomDifference()
        for (index, level) in [-48, 0, 54].enumerated() {
            let lit = try reference { x, _ in 135 + level + (x - 80) / 2 }
            let frame = sample(lit, objects: chair + arm)
            let score = try #require(RoomDifference.agreement(in: sample(lit), reference: empty))
            #expect(score > 0.98)
            #expect(filter.mask(in: frame, reference: empty, time: Double(index) / 30) == mask(chair + arm))
        }
    }

    @Test func aCameraPanCannotTurnDisplacedWallEdgesIntoEquipment() throws {
        let empty = try reference { x, _ in x % 32 < 6 ? 59 : 191 }
        let moved = try reference { x, _ in (x + 6) % 32 < 6 ? 59 : 191 }
        let frame = sample(moved, objects: chair + arm)
        var filter = RoomDifference()
        #expect(RoomDifference.agreement(in: frame, reference: empty) == nil)
        #expect(filter.mask(in: frame, reference: empty, time: 0) == mask([]))
    }

    @Test func missingPersonBadSizesOrLargeChangesDisableAllAdditions() throws {
        let empty = try reference()
        var filter = RoomDifference()
        for people in [[], [112, 104], Array(0..<(width * height))] {
            let frame = sample(empty, objects: chair + arm, people: people)
            #expect(filter.mask(in: frame, reference: empty, time: 0) == mask([]))
        }
        let tooMuch = sample(empty, objects: chair + arm + block(0..<60, 0..<90))
        #expect(filter.mask(in: tooMuch, reference: empty, time: 0) == mask([]))
        let moved = try reference { _, _ in 64 }
        let frame = sample(moved, objects: chair)
        #expect(filter.mask(in: frame, reference: empty, time: 0) == mask([]))
        let invalid = AccessorySamples(rgba: [], alpha: mask(person), width: width, height: height)
        #expect(filter.mask(in: invalid, reference: empty, time: 0) == mask([]))
        #expect(filter.mask(in: sample(empty, objects: arm), reference: empty, time: .nan) == mask([]))
    }

    @Test func liveScaleBoomAndHighBackAreAvailableOnTheFirstFrame() throws {
        let w = 512, h = 288
        var rgba = [UInt8](repeating: 255, count: w * h * 4)
        var alpha = [UInt8](repeating: 0, count: w * h)
        for p in 0..<(w * h) {
            let value = UInt8(112 + ((p % w / 63 + p / w / 51) % 3) * 52)
            for c in 0..<3 { rgba[p * 4 + c] = value }
        }
        let empty = try #require(RoomReference(width: w, height: h, rgba: rgba))
        for y in 34..<h {
            for x in 208..<307 { alpha[y * w + x] = 255 }
        }
        let backrest = (10..<h).flatMap { y in (314..<390).map { y * w + $0 } }
        let boom = (0..<185).flatMap { x in (0..<5).map { (81 + $0 + x / 3) * w + x } }
        for p in backrest + boom { rgba[p * 4 + 1] = 29 }
        let frame = AccessorySamples(rgba: rgba, alpha: alpha, width: w, height: h)
        var filter = RoomDifference()
        let output = filter.mask(in: frame, reference: empty, time: 0)
        #expect(output.count(where: { $0 == 255 }) == backrest.count + boom.count)
        let score = try #require(RoomDifference.agreement(in: frame, reference: empty))
        #expect(score >= 0.75)
    }

    private func reference(_ value: (Int, Int) -> Int = { _, _ in 182 }) throws -> RoomReference {
        var rgba = [UInt8](repeating: 255, count: width * height * 4)
        for p in 0..<(width * height) {
            let gray = UInt8(value(p % width, p / width))
            for c in 0..<3 { rgba[4 * p + c] = gray }
        }
        return try #require(RoomReference(width: width, height: height, rgba: rgba))
    }

    private func sample(_ background: RoomReference, objects: [Int] = [], color: [UInt8] = [165, 33, 207],
                        people: [Int]? = nil, pixels: [UInt8]? = nil, soft: [Int] = []) -> AccessorySamples {
        var rgba = pixels ?? background.rgba
        var alpha = mask([])
        for p in objects {
            for c in 0..<3 { rgba[p * 4 + c] = color[c] }
        }
        for p in soft { alpha[p] = 115 }
        for p in people ?? person {
            alpha[p] = 255
            for c in 0..<3 { rgba[p * 4 + c] = 70 }
        }
        return AccessorySamples(rgba: rgba, alpha: alpha, width: width, height: height)
    }

    private func block(_ xs: Range<Int>, _ ys: Range<Int>) -> [Int] {
        ys.flatMap { y in xs.map { y * width + $0 } }
    }

    private func mask(_ positions: [Int]) -> [UInt8] {
        var output = [UInt8](repeating: 0, count: width * height)
        for p in positions { output[p] = 255 }
        return output
    }
}
