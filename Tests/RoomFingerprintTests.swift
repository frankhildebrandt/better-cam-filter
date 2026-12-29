import Foundation
import Testing
@testable import BetterCamCore

struct RoomFingerprintTests {
    @Test func theSameRoomSurvivesExposureResolutionAndPersonChanges() throws {
        let stored = try #require(RoomFingerprint(frame(width: 512, person: 19..<36)))
        let monitor = try #require(RoomFingerprint(frame(width: 320, person: 32..<47) {
            self.office($0, $1) * 4 / 5 + 28
        }))
        let score = try #require(stored.similarity(to: monitor))
        #expect(score >= 0.80 && score <= 1)
        #expect(score == monitor.similarity(to: stored))
    }

    @Test func otherAnglesAndOtherRoomsScoreBelowTheSelectionMargin() throws {
        let reference = try #require(RoomFingerprint(frame(person: 21..<37)))
        let original = try #require(reference.similarity(to: reference))
        #expect(original == 1)
        let mirrored = frame { self.office(63 - $0, $1) }
        let shifted = frame { self.office(($0 + 12) % 64, $1) }
        let shelving = frame { x, y in 30 + ((x / 8 + 3 * (y / 8)) % 5) * 40 }
        for other in [mirrored, shifted, shelving] {
            let candidate = try #require(RoomFingerprint(other))
            let score = try #require(reference.similarity(to: candidate))
            #expect(score >= 0 && score < 0.71)
        }
        let nearDuplicate = try #require(RoomFingerprint(frame { x, y in
            x < 4 && y < 4 ? 20 : self.office(x, y)
        }))
        let lookalike = try #require(reference.similarity(to: nearDuplicate))
        #expect(original - lookalike < 0.09)
    }

    @Test func uniformWallsAndOneDirectionalGradientsHaveNoFingerprint() {
        let uniform = frame { _, _ in 91 }
        let horizontal = frame { x, _ in 20 + 3 * x }
        let diagonal = frame { x, y in 12 + 2 * x + 3 * y }
        for input in [uniform, horizontal, diagonal] {
            #expect(RoomFingerprint(input) == nil)
            var learning = RoomFingerprintLearning()
            for _ in 0..<24 { learning.observe(input) }
            #expect(learning.fingerprint() == nil)
        }
    }

    @Test func encodedFingerprintExcludesThePersonAndNeighboringCells() throws {
        let first = try #require(RoomFingerprint(frame(person: 24..<36)))
        let second = try #require(RoomFingerprint(frame(person: 24..<36) { x, y in
            (20..<40).contains(x) && y >= 4 ? 255 : self.office(x, y)
        }))
        #expect(first == second)
        let data = try JSONEncoder().encode(first)
        #expect(data.count < 256)
        #expect(try JSONDecoder().decode(RoomFingerprint.self, from: data) == first)
        #expect(RoomFingerprint(frame { self.office($0, $1) + 8 }) == RoomFingerprint(frame()))
    }

    @Test func disjointVisibleAreasAndInsufficientOverlapCannotMatch() throws {
        let left = try #require(RoomFingerprint(frame(person: 32..<64, from: 0)))
        let right = try #require(RoomFingerprint(frame(person: 0..<32, from: 0)))
        #expect(left.similarity(to: right) == nil)
        #expect(RoomFingerprint(frame(person: 0..<64, from: 0)) == nil)
    }

    @Test func consensusIgnoresOutliersAndRejectsAnUnstableTrainingView() throws {
        let reference = frame()
        let inverted = frame { 255 - self.office($0, $1) }
        let original = try #require(RoomFingerprint(reference))
        var stable = RoomFingerprintLearning()
        var moving = RoomFingerprintLearning()
        for i in 0..<24 {
            stable.observe(i.isMultiple(of: 6) ? inverted : reference)
            moving.observe(i.isMultiple(of: 2) ? inverted : reference)
            if i == 8 { #expect(stable.fingerprint() == nil) }
        }
        let learned = try #require(stable.fingerprint())
        #expect(learned == original)
        #expect(moving.fingerprint() == nil)
    }

    @Test func invalidFramesAndCorruptDescriptorsAreRejected() throws {
        #expect(RoomFingerprint(AccessorySamples(rgba: [], alpha: [], width: Int.max, height: 8)) == nil)
        let valid = try #require(RoomFingerprint(frame()))
        for bytes in [Data(), Data(repeating: 0, count: 144), Data(repeating: 255, count: 144)] {
            let data = try JSONEncoder().encode(["cells": bytes])
            let corrupt = try JSONDecoder().decode(RoomFingerprint.self, from: data)
            #expect(!corrupt.isValid)
            #expect(corrupt.similarity(to: valid) == nil)
            #expect(valid.similarity(to: corrupt) == nil)
        }
    }

    @Test func aFullLearningCycleAtCameraScaleRetainsOnlyTheCompactDescriptor() throws {
        let input = frame(width: 512, person: 24..<38)
        var learning = RoomFingerprintLearning()
        for _ in 0..<24 { learning.observe(input) }
        let fingerprint = try #require(learning.fingerprint())
        #expect(fingerprint == RoomFingerprint(input))
        #expect(try JSONEncoder().encode(fingerprint).count < 256)
    }

    private func office(_ x: Int, _ y: Int) -> Int {
        if (3...19).contains(x), (3...22).contains(y) { return x == 12 || y == 12 ? 58 : 231 }
        if x >= 44 && (6...32).contains(y) { return y % 8 < 2 || x % 13 < 2 ? 32 : 118 }
        if y >= 29 { return 54 }
        return 182 - x / 3
    }

    private func frame(width: Int = 64, person: Range<Int> = 0..<0, from: Int = 8,
                       brightness: ((Int, Int) -> Int)? = nil) -> AccessorySamples {
        let height = width * 9 / 16
        var alpha = [UInt8](repeating: 0, count: width * height)
        var rgba = [UInt8](repeating: 255, count: width * height * 4)
        for pixel in alpha.indices {
            let x = pixel % width * 64 / width, y = pixel / width * 36 / height
            let color = UInt8((brightness ?? office)(x, y))
            if person.contains(x) && y >= from { alpha[pixel] = 255 }
            for c in 0..<3 { rgba[pixel * 4 + c] = color }
        }
        return AccessorySamples(rgba: rgba, alpha: alpha, width: width, height: height)
    }
}
