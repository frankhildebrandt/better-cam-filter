import CoreGraphics
import Foundation
import Testing
@testable import BetterCamCore

struct FaceTrackerTests {
    /// Somebody whose camera stands beside the screen, so the usual posture is not zero.
    private static let usual = FaceMeasure(yaw: 12, pitch: -4, roll: 3, eyes: 0.28, smile: -0.02)

    /// Follow a person for some seconds with 60 pictures each. The trembling is as strong as in a real measurement.
    private struct Person {
        var tracker = FaceTracker()
        var frame = 0

        mutating func hold(_ seconds: Double, _ change: (inout FaceMeasure) -> Void = { _ in }) -> [FaceMovement] {
            (0..<Int(seconds * 60)).compactMap { _ in
                frame += 1
                let noise = sin(Double(frame) * 12.9898) * 43758.5453, share = 2 * (noise - noise.rounded(.down)) - 1
                var measure = usual
                change(&measure)
                measure.yaw += 1.5 * share
                measure.pitch -= 2 * share
                measure.roll += share
                measure.eyes += 0.015 * share
                measure.smile -= 0.006 * share
                return tracker.follow(measure, at: Double(frame) / 60)
            }
        }
    }

    @Test func theUsualPostureIsStraightWhereverTheCameraStands() {
        var person = Person()
        #expect(person.hold(Double(FaceTracker.introduction - 1) / 60).isEmpty)
        let calm = person.hold(3).suffix(120)
        #expect(calm.allSatisfy { abs($0.yaw) < 1.5 && abs($0.pitch) < 1.5 && abs($0.roll) < 1 })
        #expect(calm.allSatisfy { $0.closed < 0.05 && $0.smile < 0.1 })
    }

    @Test func aRestingHeadDoesNotTremble() {
        var person = Person()
        let calm = person.hold(4).suffix(120).map(\.yaw)
        let steps = zip(calm, calm.dropFirst()).map { abs($1 - $0) }
        #expect(steps.reduce(0, +) / Double(steps.count) < 0.25)
    }

    @Test func aTurnArrivesWithinATenthOfASecond() throws {
        var person = Person()
        _ = person.hold(2)
        // As fast as somebody looks to the side: 40 degrees in half a second.
        var frame = 0
        let turn = person.hold(0.5) { frame += 1; $0.yaw += 40 * Double(frame) / 30 }
        let last = try #require(turn.last)
        #expect(last.yaw > 40 - 80 * 0.1)
    }

    @Test func everyBlinkClosesTheEyesAndOpensThemAgain() throws {
        var person = Person()
        _ = person.hold(3)
        for _ in 0..<5 {
            #expect(try #require(person.hold(0.12) { $0.eyes = 0.06 }.last).closed > 0.95)
            #expect(try #require(person.hold(0.4).last).closed < 0.05)
        }
    }

    @Test func eyesStayClosedAsLongAsThePersonKeepsThemClosed() throws {
        var person = Person()
        _ = person.hold(5)
        // A closure longer than the tracking window must not become the new open-eye reference.
        #expect(person.hold(8) { $0.eyes = 0.06 }.allSatisfy { $0.closed > 0.95 })
        #expect(person.hold(0.5).allSatisfy { $0.closed < 0.05 })
    }

    @Test func openingEyesWideDoesNotPreventLearningTheUsualPostureAgain() {
        var person = Person()
        _ = person.hold(5)
        _ = person.hold(2) { $0.eyes = 0.50 }
        let resting = person.hold(6)
        #expect(resting.suffix(60).allSatisfy { $0.closed < 0.05 })
        #expect(person.hold(6) { $0.eyes = 0.06 }.allSatisfy { $0.closed > 0.95 })
    }

    @Test func oneInvalidMeasurementCannotPoisonLaterMovements() throws {
        var person = Person()
        _ = person.hold(2)
        #expect(person.hold(0.02) { $0.yaw = .nan }.isEmpty)
        let next = try #require(person.hold(0.02).last)
        #expect(try JSONDecoder().decode(FaceMovement.self, from: next.line) == next)
    }

    /// The numbers are those of a real person who looked at the keyboard.
    @Test func aLookDownIsNoBlinkButClosedEyesAre() throws {
        var person = Person()
        _ = person.hold(3)
        let down = person.hold(7) { $0.pitch += 18; $0.eyes = 0.12 }.dropFirst(30)
        #expect(down.allSatisfy { $0.closed < 0.3 })
        #expect(try #require(person.hold(0.12) { $0.pitch += 18; $0.eyes = 0.05 }.last).closed > 0.9)
        #expect(person.hold(1).dropFirst(30).allSatisfy { $0.closed < 0.05 })
    }

    @Test func aSmileShowsAndARaisedHeadIsNone() throws {
        var person = Person()
        _ = person.hold(2)
        #expect(try #require(person.hold(1) { $0.smile += 0.045 }.last).smile > 0.8)
        #expect(try #require(person.hold(1).last).smile < 0.1)
        let nod = person.hold(1) { $0.pitch += 20; $0.smile += 0.06 }
        #expect(try #require(nod.last).smile < 0.1)
    }

    @Test func aMovementIsOneLineOfNumbers() throws {
        let movement = FaceMovement(yaw: 1.5, pitch: -2, roll: 0, closed: 1, smile: 0.25)
        let line = try movement.line
        #expect(line.last == UInt8(ascii: "\n") && line.filter { $0 == UInt8(ascii: "\n") }.count == 1)
        #expect(try JSONDecoder().decode(FaceMovement.self, from: line) == movement)
    }
}

struct FaceShapeTests {
    private func turned(_ points: [CGPoint], by degrees: Double) -> [CGPoint] {
        points.map { $0.applying(CGAffineTransform(rotationAngle: degrees * .pi / 180)) }
    }

    @Test(arguments: [-40.0, 0, 25])
    func aTiltedHeadKeepsItsShape(degrees: Double) throws {
        let eye = [CGPoint(x: 0, y: 0), CGPoint(x: 20, y: 5), CGPoint(x: 40, y: 0), CGPoint(x: 20, y: -5)]
        #expect(abs(try #require(FaceShape.openness(of: turned(eye, by: degrees))) - 0.25) < 0.02)
        let eyes = turned([CGPoint(x: -30, y: 50), CGPoint(x: 30, y: 50)], by: degrees)
        let lips = turned([CGPoint(x: -25, y: 6), CGPoint(x: 0, y: 0), CGPoint(x: 25, y: 6)], by: degrees)
        let lift = try #require(FaceShape.lift(of: lips, leftEye: eyes[0], rightEye: eyes[1]))
        #expect(abs(lift - 2.0 / 60) < 0.001)
    }

    @Test func withoutPointsThereIsNoShape() {
        #expect(FaceShape.openness(of: []) == nil)
        #expect(FaceShape.lift(of: [], leftEye: .zero, rightEye: CGPoint(x: 1, y: 0)) == nil)
    }
}
