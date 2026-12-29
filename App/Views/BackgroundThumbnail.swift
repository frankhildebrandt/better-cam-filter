import ImageIO
import SwiftUI

struct BackgroundThumbnail: View {
    let url: URL
    var height: CGFloat = 112
    @State private var thumbnail: CGImage?
    @State private var failed = false

    var body: some View {
        Color.black.opacity(0.12)
            .aspectRatio(16 / 9, contentMode: .fit)
            .frame(maxWidth: height * 16 / 9)
            .overlay {
                if let thumbnail {
                    Image(decorative: thumbnail, scale: 1).resizable().scaledToFill()
                } else if failed {
                    Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                        .accessibilityLabel("Bild nicht verfügbar").help("Das Bild konnte nicht geladen werden.")
                } else {
                    Image(systemName: "photo").font(.title2).foregroundStyle(.secondary)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .task(id: url, priority: .utility) {
                thumbnail = nil
                failed = false
                let image = await ThumbnailCache.shared.image(for: url)
                guard !Task.isCancelled else { return }
                thumbnail = image
                failed = image == nil
            }
            .onDisappear { thumbnail = nil }
    }
}

/// Serialize image decoding and share downsampled previews between the grid and sidebar.
private actor ThumbnailCache {
    static let shared = ThumbnailCache()
    private let images = NSCache<NSURL, CGImage>()

    private init() {
        images.totalCostLimit = 32 * 1024 * 1024
        images.countLimit = 96
    }

    func image(for url: URL) -> CGImage? {
        guard !Task.isCancelled else { return nil }
        if let cached = images.object(forKey: url as NSURL) { return cached }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 512,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              !Task.isCancelled,
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              !Task.isCancelled else { return nil }
        images.setObject(image, forKey: url as NSURL, cost: image.bytesPerRow * image.height)
        return image
    }
}
