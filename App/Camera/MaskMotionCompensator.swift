import CoreImage
import Metal
import Vision

/// Estimate motion at low resolution and sample the original full-resolution matte.
enum MaskMotionCompensator {
    private static let kernel: CIKernel? = {
        guard MTLCreateSystemDefaultDevice()?.supportsDynamicLibraries == true else { return nil }
        return try? CIKernel.kernels(withMetalString: """
        #include <CoreImage/CoreImage.h>
        using namespace metal;
        [[ stitchable ]] float4 moveMask(coreimage::sampler mask, coreimage::sampler flow,
                                          float2 pixelScale, coreimage::destination dest) {
            float2 motion = flow.sample(flow.coord()).rg * pixelScale;
            return mask.sample(mask.transform(dest.coord() + motion));
        }
        """).first
    }()

    static func analysisImage(_ image: CIImage, maximumDimension: Int = 320) -> CIImage {
        let scale = min(1, CGFloat(maximumDimension) / max(image.extent.width, image.extent.height))
        let bounds = CGRect(x: 0, y: 0, width: max(1, (image.extent.width * scale).rounded()),
                            height: max(1, (image.extent.height * scale).rounded()))
        return FrameComposition.alignMask(image, to: bounds)
    }

    /// Keep detailed contours on stationary objects and use this frame's person matte where pixels changed.
    static func updatePerson(mask: CIImage, reference: CIImage, current: CIImage, livePerson: CIImage) -> CIImage {
        let small = analysisImage(current)
        let changes = small.applyingFilter("CIDifferenceBlendMode", parameters: [kCIInputBackgroundImageKey: reference])
            .applyingFilter("CIMaximumComponent")
            .applyingFilter("CIColorThreshold", parameters: ["inputThreshold": 0.045])
            .clampedToExtent()
            .applyingFilter("CIMorphologyMaximum", parameters: [kCIInputRadiusKey: 2])
            .applyingGaussianBlur(sigma: 1)
            .cropped(to: small.extent)
        return livePerson.applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: mask, kCIInputMaskImageKey: FrameComposition.alignMask(changes, to: current.extent)
        ]).cropped(to: current.extent)
    }

    static func align(mask: CIImage, reference: CIImage, current: CIImage) -> CIImage {
        let small = analysisImage(current)
        guard let kernel, small.extent == reference.extent else { return mask }
        // Backward flow gives the source coordinate for each pixel of the current frame.
        let request = VNGenerateOpticalFlowRequest(targetedCIImage: reference, options: [:])
        request.revision = VNGenerateOpticalFlowRequestRevision1
        request.computationAccuracy = .low
        request.outputPixelFormat = kCVPixelFormatType_TwoComponent32Float
        do { try VNImageRequestHandler(ciImage: small, options: [:]).perform([request]) }
        catch { return mask }
        guard let buffer = request.results?.first?.pixelBuffer else { return mask }
        let bounds = current.extent
        let flow = CIImage(cvPixelBuffer: buffer, options: [.colorSpace: NSNull()])
        let vectors = FrameComposition.alignMask(flow, to: bounds)
        // Vision vectors use top-left pixel coordinates. Core Image uses bottom-left.
        let scale = CIVector(x: bounds.width / small.extent.width, y: -bounds.height / small.extent.height)
        return kernel.apply(extent: bounds, roiCallback: { input, rect in input == 0 ? bounds : rect },
                            arguments: [mask, vectors, scale]) ?? mask
    }
}
