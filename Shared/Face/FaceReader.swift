import CoreImage
import Vision

/// Measures the largest face in a picture. An instance is confined to one queue.
final class FaceReader {
    private static let width: CGFloat = 1280
    private let handler = VNSequenceRequestHandler()

    /// Nil if nobody is in the picture.
    func measure(_ image: CIImage) throws -> FaceMeasure? {
        let factor = min(1, Self.width / image.extent.width)
        let small = image.transformed(by: CGAffineTransform(scaleX: factor, y: factor))
        let search = VNDetectFaceRectanglesRequest()
        try handler.perform([search], on: small)
        guard let face = search.results?.max(by: { $0.boundingBox.width < $1.boundingBox.width }) else { return nil }
        let detail = VNDetectFaceLandmarksRequest()
        detail.inputFaceObservations = [face]
        try handler.perform([detail], on: small)
        guard let landmarks = detail.results?.first?.landmarks else { return nil }
        return Self.measure(landmarks, of: face, in: small.extent.size)
    }

    private static func measure(_ landmarks: VNFaceLandmarks2D, of face: VNFaceObservation, in size: CGSize) -> FaceMeasure? {
        let points = { (region: VNFaceLandmarkRegion2D?) in region?.pointsInImage(imageSize: size) ?? [] }
        // Vision names the eyes as they appear in the picture or as the person has them, so sort them by place.
        let eyes = [points(landmarks.leftEye), points(landmarks.rightEye)]
            .sorted { FaceShape.center(of: $0).x < FaceShape.center(of: $1).x }
        let centers = eyes.map(FaceShape.center)
        let open = eyes.compactMap(FaceShape.openness)
        guard let yaw = face.yaw, let pitch = face.pitch, let roll = face.roll, open.count == 2,
              let smile = FaceShape.lift(of: points(landmarks.outerLips), leftEye: centers[0], rightEye: centers[1])
        else { return nil }
        let degrees = { (angle: NSNumber) in angle.doubleValue * 180 / .pi }
        return FaceMeasure(yaw: degrees(yaw), pitch: degrees(pitch), roll: degrees(roll),
                           eyes: (open[0] + open[1]) / 2, smile: smile)
    }
}
