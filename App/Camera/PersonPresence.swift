import CoreImage
import Vision

/// Presence is independent of the selected object model, accessories and painted keep regions.
/// Only rectangles are requested. No face features, identifiers or pictures are retained.
final class PersonPresence {
    private let faces = VNDetectFaceRectanglesRequest()
    private let bodies = VNDetectHumanRectanglesRequest()
    private var gate = PresenceGate()
    private var lastCheck: Double?

    func reset() {
        gate = PresenceGate()
        lastCheck = nil
    }

    func check(_ image: CIImage, at time: Double, delay: AbsenceDelay) -> CameraPrivacy {
        if let lastCheck, time >= lastCheck, time - lastCheck < 0.24 { return gate.state }
        lastCheck = time
        let scale = min(1, 480 / image.extent.width)
        let thumbnail = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        bodies.upperBodyOnly = true
        do {
            try VNImageRequestHandler(ciImage: thumbnail, orientation: .up).perform([faces, bodies])
            let face = faces.results?.contains { $0.confidence >= 0.6 && $0.boundingBox.height >= 0.09 } ?? false
            let body = bodies.results?.contains { $0.confidence >= 0.65 && $0.boundingBox.height >= 0.2 } ?? false
            return gate.observe(face || body, at: time, delay: delay)
        } catch {
            return gate.observe(nil, at: time, delay: delay)
        }
    }
}
