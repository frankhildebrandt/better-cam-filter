import CoreImage

/// The picture for the HyprAvatar stage: the camera's colors above and the opacity of the person below.
/// Every output format shares one size, because the stage shows the person smaller than that anyway.
enum StagePicture {
    static let half = CGRect(x: 0, y: 0, width: 1920, height: 1080)
    static let bounds = CGRect(x: 0, y: 0, width: half.width, height: 2 * half.height)
    static let colorSpace = CGColorSpace(name: CGColorSpace.itur_709)!

    static func pack(_ foreground: CIImage, mask: CIImage) -> CIImage {
        FrameComposition.aspectFill(foreground, in: half)
            .transformed(by: CGAffineTransform(translationX: 0, y: half.height))
            .composited(over: opacity(mask))
            .cropped(to: bounds)
    }

    /// Read the mask as compositing does. Its values are no colors, so rendering into `colorSpace` must not change them.
    private static func opacity(_ mask: CIImage) -> CIImage {
        let gray = CIImage(color: .white).cropped(to: half).applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: CIImage(color: .black).cropped(to: half),
            kCIInputMaskImageKey: FrameComposition.alignMask(mask, to: half)
        ])
        return gray.matchedToWorkingSpace(from: colorSpace) ?? gray
    }
}
