import CoreImage
import CoreText
import Foundation

/// A self-contained, opaque pause screen. It has no dependency on the current camera frame.
enum AwayPicture {
    static func make() -> CIImage {
        let bounds = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        let fallback = CIImage(color: CIColor(red: 0.07, green: 0.12, blue: 0.17)).cropped(to: bounds)
        let space = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(data: nil, width: 1920, height: 1080, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue),
              let gradient = CGGradient(colorsSpace: space,
                                        colors: [CGColor(red: 0.09, green: 0.25, blue: 0.29, alpha: 1),
                                                 CGColor(red: 0.05, green: 0.09, blue: 0.15, alpha: 1)] as CFArray,
                                        locations: [0, 1]) else { return fallback }
        context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: bounds.maxY),
                                   end: CGPoint(x: bounds.maxX, y: 0), options: [])
        context.setFillColor(red: 0.45, green: 0.85, blue: 0.81, alpha: 1)
        for x in [926, 972] {
            let rect = CGRect(x: x, y: 566, width: 22, height: 80)
            context.addPath(CGPath(roundedRect: rect, cornerWidth: 9, cornerHeight: 9, transform: nil))
            context.fillPath()
        }
        let text = NSAttributedString(string: "Kurz abwesend", attributes: [
            .init(kCTFontAttributeName as String): CTFontCreateWithName("HelveticaNeue-Medium" as CFString, 62, nil),
            .init(kCTForegroundColorAttributeName as String): CGColor(gray: 1, alpha: 1)
        ])
        let line = CTLineCreateWithAttributedString(text)
        let width = CTLineGetTypographicBounds(line, nil, nil, nil)
        context.textPosition = CGPoint(x: bounds.midX - width / 2, y: 460)
        CTLineDraw(line, context)
        guard let image = context.makeImage() else { return fallback }
        return CIImage(cgImage: image)
    }
}
