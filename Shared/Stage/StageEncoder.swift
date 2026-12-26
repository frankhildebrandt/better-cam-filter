import CoreMedia
import Foundation
import VideoToolbox

/// Compresses stage pictures with H.264 for one client. The first frame of every encoder is a key frame.
final class StageEncoder {
    private let session: VTCompressionSession

    init() throws {
        var session: VTCompressionSession?
        try VideoBuffers.check(VTCompressionSessionCreate(
            allocator: nil, width: Int32(StagePicture.bounds.width), height: Int32(StagePicture.bounds.height),
            codecType: kCMVideoCodecType_H264,
            encoderSpecification: [kVTVideoEncoderSpecification_EnableLowLatencyRateControl: true] as CFDictionary,
            imageBufferAttributes: nil, compressedDataAllocator: nil, outputCallback: nil, refcon: nil,
            compressionSessionOut: &session
        ))
        guard let session else { throw VideoError.allocation }
        self.session = session
        try VideoBuffers.check(VTSessionSetProperties(session, propertyDictionary: [
            kVTCompressionPropertyKey_RealTime: true,
            kVTCompressionPropertyKey_AllowFrameReordering: false,
            kVTCompressionPropertyKey_AverageBitRate: 20_000_000,
            kVTCompressionPropertyKey_ColorPrimaries: kCMFormatDescriptionColorPrimaries_ITU_R_709_2,
            kVTCompressionPropertyKey_TransferFunction: kCMFormatDescriptionTransferFunction_ITU_R_709_2,
            kVTCompressionPropertyKey_YCbCrMatrix: kCMFormatDescriptionYCbCrMatrix_ITU_R_709_2
        ] as CFDictionary))
    }

    /// The completion runs on a VideoToolbox thread. It receives nil if the frame was dropped or failed.
    func encode(_ buffer: CVPixelBuffer, at time: CMTime, forceKeyFrame: Bool,
                completion: @escaping @Sendable (EncodedStageFrame?) -> Void) {
        let options = forceKeyFrame ? [kVTEncodeFrameOptionKey_ForceKeyFrame: true] as CFDictionary : nil
        let status = VTCompressionSessionEncodeFrame(
            session, imageBuffer: buffer, presentationTimeStamp: time, duration: .invalid,
            frameProperties: options, infoFlagsOut: nil
        ) { status, _, sample in completion(status == noErr ? sample.flatMap(EncodedStageFrame.init) : nil) }
        if status != noErr { completion(nil) }
    }

    deinit { VTCompressionSessionInvalidate(session) }
}

/// A compressed frame with everything a decoder needs to begin with it.
struct EncodedStageFrame: Sendable {
    let setup: Data
    let data: Data
    let isKey: Bool

    init?(_ sample: CMSampleBuffer) {
        guard let format = sample.formatDescription, let data = try? sample.dataBuffer?.dataBytes(),
              let atoms = CMFormatDescriptionGetExtension(
                format, extensionKey: kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms
              ) as? [String: Any], let setup = atoms["avcC"] as? Data else { return nil }
        let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[CFString: Any]]
        self.setup = setup
        self.data = data
        isKey = attachments?.first?[kCMSampleAttachmentKey_NotSync] as? Bool != true
    }
}
