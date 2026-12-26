import CoreMedia
import CoreVideo
import Foundation
import VideoToolbox

/// Decodes the H.264 pictures of a HyprAvatar stage one by one, without waiting for later ones.
final class StageDecoder {
    private var format: CMVideoFormatDescription?
    private var session: VTDecompressionSession?

    /// Begin a stream with its avcC record. The pictures can be shown without another conversion.
    func configure(_ setup: Data) throws {
        invalidate()
        let atoms = [kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms: ["avcC": setup]] as CFDictionary
        // The decoder takes the real size from the record.
        try VideoBuffers.check(CMVideoFormatDescriptionCreate(
            allocator: nil, codecType: kCMVideoCodecType_H264, width: Int32(CameraConfiguration.width),
            height: Int32(CameraConfiguration.height), extensions: atoms, formatDescriptionOut: &format
        ))
        let pictures: [CFString: Any] = [
            kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA,
            kCVPixelBufferIOSurfacePropertiesKey: [:] as [String: Any],
            kCVPixelBufferMetalCompatibilityKey: true
        ]
        guard let format else { throw VideoError.allocation }
        try VideoBuffers.check(VTDecompressionSessionCreate(
            allocator: nil, formatDescription: format, decoderSpecification: nil,
            imageBufferAttributes: pictures as CFDictionary, outputCallback: nil, decompressionSessionOut: &session
        ))
        guard let session else { throw VideoError.allocation }
        VTSessionSetProperty(session, key: kVTDecompressionPropertyKey_RealTime, value: kCFBooleanTrue)
    }

    /// The picture is there when this returns.
    func decode(_ data: Data) throws -> CVPixelBuffer? {
        guard let session, let format else { throw VideoError.allocation }
        let block = try CMBlockBuffer(length: data.count)
        try data.withUnsafeBytes { try block.replaceDataBytes(with: $0) }
        let sample = try CMSampleBuffer(dataBuffer: block, formatDescription: format, numSamples: 1,
                                        sampleTimings: [], sampleSizes: [data.count])
        let answer = Answer()
        let status = VTDecompressionSessionDecodeFrame(session, sampleBuffer: sample, flags: [], infoFlagsOut: nil) {
            status, _, image, _, _ in
            answer.status = status
            answer.picture = image
        }
        try VideoBuffers.check(status)
        try VideoBuffers.check(answer.status)
        return answer.picture
    }

    /// Without asynchronous flags VideoToolbox answers before the call returns, so nobody else uses it meanwhile.
    private final class Answer: @unchecked Sendable {
        var status = noErr
        var picture: CVPixelBuffer?
    }

    private func invalidate() {
        if let session { VTDecompressionSessionInvalidate(session) }
        session = nil
    }

    deinit { invalidate() }
}
