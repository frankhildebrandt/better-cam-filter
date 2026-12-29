import Testing
@testable import BetterCamCore

struct RoomJitterTests {
    private let width = 512, height = 288

    @Test func smallVibrationsAndLightingChangesPreserveMovingGearAndRoomIdentity() throws {
        let room = try reference()
        let studio = RoomProfile(cameraID: "camera", name: "Studio", reference: room)
        let other = RoomProfile(cameraID: "camera", name: "Office", reference: try reference(mirrored: true))
        var recognition = RoomRecognition()
        var difference = RoomDifference()
        let changes = [(3.0, -2.0, 19), (-1.5, 0.75, -20), (0.25, 1.5, 8), (-2.75, -1.25, 20)]
        for (index, change) in changes.enumerated() {
            let (dx, dy, light) = change
            let scene = frame(room, dx: dx, dy: dy, light: light, movement: index)
            let mask = difference.mask(in: scene.frame, reference: room, time: Double(index) / 30)
            let backrest = scene.chair.count { mask[$0] != 0 }
            let microphone = scene.boom.count { mask[$0] != 0 }
            let leaks = mask.count { $0 != 0 } - backrest - microphone
            #expect(backrest * 100 >= scene.chair.count * 98, "Frame \(index)")
            #expect(microphone * 100 >= scene.boom.count * 95, "Frame \(index)")
            #expect(leaks < width * height / 1_000, "Frame \(index)")
            recognition.observe(scene.frame, time: Double(index) / 2, profiles: [other, studio])
            if index >= 2 { #expect(recognition.status == .matched(studio.id)) }
        }
    }

    @Test func aLargerCameraPanCannotRevealDisplacedShelves() throws {
        let room = try reference()
        let scene = frame(room, dx: 26, dy: -18, light: 12, movement: 0)
        var difference = RoomDifference()
        let mask = difference.mask(in: scene.frame, reference: room, time: 0)
        #expect(!mask.contains(255))
    }

    @Test func slightTiltAndVibrationDoNotRevealTheBookcase() throws {
        let room = try reference()
        var difference = RoomDifference()
        for tilt in [-0.0025, 0.0025] {
            let scene = frame(room, dx: 1.25, dy: -2.25, light: 24, movement: 1, tilt: tilt)
            let mask = difference.mask(in: scene.frame, reference: room, time: 0.04 + tilt)
            let kept = scene.chair.count { mask[$0] != 0 } + scene.boom.count { mask[$0] != 0 }
            #expect(kept * 100 >= (scene.chair.count + scene.boom.count) * 98)
            #expect(mask.count { $0 != 0 } - kept < width * height / 1_000)
        }
    }

    /// A bookcase with staggered vertical edges and rails crossing the path of the boom.
    private func reference(mirrored: Bool = false) throws -> RoomReference {
        var rgba = [UInt8](repeating: 255, count: width * height * 4)
        for p in 0..<(width * height) {
            let x = mirrored ? width - p % width - 1 : p % width
            let y = p / width, row = y / 47
            let column = (x + 7 * row) / 39
            let value = y % 47 < 4 ? 84 : 105 + (column * 3 + row * 2 + row * column) % 5 * 22
            for c in 0..<3 { rgba[4 * p + c] = UInt8(value) }
        }
        return try #require(RoomReference(width: width, height: height, rgba: rgba))
    }

    /// Render the shifted scene first, then move the equipment independently in live coordinates.
    private func frame(_ room: RoomReference, dx: Double, dy: Double, light: Int, movement: Int, tilt: Double = 0)
        -> (frame: AccessorySamples, chair: [Int], boom: [Int]) {
        var rgba = room.rgba
        var alpha = [UInt8](repeating: 0, count: width * height)
        var chair = [Int](), boom = [Int]()
        for p in alpha.indices {
            let x = p % width, y = p / width
            if (208..<307).contains(x), y >= 34 {
                alpha[p] = 255
            } else if (312..<366).contains(x - movement * 5), y >= 12 {
                chair.append(p)
            } else if x < 193, (70..<75).contains(y - x / 3 - movement * 12) {
                boom.append(p)
            } else {
                let value = interpolated(room, x: Double(x) + dx - tilt * Double(y - height / 2),
                                         y: Double(y) + dy + tilt * Double(x - width / 2))
                let luminance = value + light + (32 * x / (width - 1) - 16)
                rgba[4 * p] = UInt8(luminance + 8)
                rgba[4 * p + 1] = UInt8(luminance)
                rgba[4 * p + 2] = UInt8(luminance - 6)
                continue
            }
            for c in 0..<3 { rgba[4 * p + c] = 15 }
        }
        return (AccessorySamples(rgba: rgba, alpha: alpha, width: width, height: height), chair, boom)
    }

    private func interpolated(_ room: RoomReference, x: Double, y: Double) -> Int {
        let u = max(0, min(Double(width - 1), x)), v = max(0, min(Double(height - 1), y))
        let left = Int(u), top = Int(v)
        let fx = u - Double(left), fy = v - Double(top)
        func row(_ y: Int) -> Double {
            let a = room.rgba[4 * (y * width + left)]
            let b = room.rgba[4 * (y * width + min(width - 1, left + 1))]
            return Double(a) * (1 - fx) + Double(b) * fx
        }
        return Int((row(top) * (1 - fy) + row(min(height - 1, top + 1)) * fy).rounded())
    }
}
