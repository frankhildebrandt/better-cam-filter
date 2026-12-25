import CoreGraphics

/// What one picture tells about a face. Angles are in degrees as the camera sees them, lengths are shares of the face.
struct FaceMeasure: Equatable, Sendable {
    var yaw = 0.0
    var pitch = 0.0
    var roll = 0.0
    /// The height of the open eyes as a share of their width.
    var eyes = 0.0
    /// How far the corners of the mouth stand above its middle, as a share of the distance between the eyes.
    var smile = 0.0
}

/// Shapes that the points of a face form. Points are counted from the lower left corner.
enum FaceShape {
    /// Height as a share of the width, also for a tilted head.
    static func openness(of points: [CGPoint]) -> Double? {
        guard let left = points.min(by: { $0.x < $1.x }), let right = points.max(by: { $0.x < $1.x }) else { return nil }
        let width = distance(left, right)
        guard width > 0 else { return nil }
        let heights = points.map { ((right.x - left.x) * ($0.y - left.y) - (right.y - left.y) * ($0.x - left.x)) / width }
        return (heights.max()! - heights.min()!) / width
    }

    /// How far the corners of the lips stand above their middle, measured along the face.
    static func lift(of lips: [CGPoint], leftEye: CGPoint, rightEye: CGPoint) -> Double? {
        let eyes = distance(leftEye, rightEye)
        guard eyes > 0, !lips.isEmpty else { return nil }
        let up = CGPoint(x: (leftEye.y - rightEye.y) / eyes, y: (rightEye.x - leftEye.x) / eyes)
        let along = CGPoint(x: up.y, y: -up.x)
        let project = { (point: CGPoint, axis: CGPoint) in point.x * axis.x + point.y * axis.y }
        let sorted = lips.sorted { project($0, along) < project($1, along) }
        let corners = (project(sorted.first!, up) + project(sorted.last!, up)) / 2
        return (corners - project(center(of: lips), up)) / eyes
    }

    static func center(of points: [CGPoint]) -> CGPoint {
        let count = CGFloat(max(points.count, 1))
        return CGPoint(x: points.map(\.x).reduce(0, +) / count, y: points.map(\.y).reduce(0, +) / count)
    }

    private static func distance(_ a: CGPoint, _ b: CGPoint) -> Double { hypot(a.x - b.x, a.y - b.y) }
}
