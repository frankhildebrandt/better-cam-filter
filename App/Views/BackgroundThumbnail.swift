import SwiftUI

struct BackgroundThumbnail: View {
    let url: URL
    var height: CGFloat = 112
    var contentMode: ContentMode = .fill
    var validate: (() throws -> URL)?
    @State private var thumbnail: CGImage?
    @State private var failed = false

    private static let images: NSCache<NSURL, CGImage> = {
        let images = NSCache<NSURL, CGImage>()
        images.totalCostLimit = 32 * 1024 * 1024
        images.countLimit = 96
        return images
    }()

    var body: some View {
        Color.black.opacity(0.12)
            .aspectRatio(16 / 9, contentMode: .fit)
            .frame(maxWidth: height * 16 / 9)
            .overlay {
                if let thumbnail {
                    Image(decorative: thumbnail, scale: 1).resizable().aspectRatio(contentMode: contentMode)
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
                do {
                    let source = try validate?() ?? url
                    if let cached = Self.images.object(forKey: source as NSURL) {
                        thumbnail = cached
                        return
                    }
                    let image = try await BackgroundImages.shared.read(source, maxDimension: 512)
                    try Task.checkCancellation()
                    Self.images.setObject(image, forKey: source as NSURL, cost: image.bytesPerRow * image.height)
                    thumbnail = image
                } catch {
                    if !Task.isCancelled { failed = true }
                }
            }
            .onDisappear { thumbnail = nil }
    }
}

extension BackgroundThumbnail {
    /// Validate the library path even when reusing a cached thumbnail.
    init(model: BackgroundLibraryModel, entry: GeneratedBackground, height: CGFloat) {
        self.init(url: model.imageURL(entry), height: height, validate: { try model.validatedImageURL(entry) })
    }
}
