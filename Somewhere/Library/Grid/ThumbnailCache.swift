import CoreGraphics
import Foundation
import ImageIO

/// Decodes card pictures off the main thread at the size they're drawn, and keeps
/// recent ones in memory so scrolling back is instant.
final class ThumbnailCache: @unchecked Sendable {
    static let shared = ThumbnailCache()

    private final class Entry {
        let image: CGImage
        init(_ image: CGImage) { self.image = image }
    }

    private struct DecodedImage: @unchecked Sendable {
        let image: CGImage?
    }

    private let cache = NSCache<NSString, Entry>()

    init(costLimit: Int = 256 * 1024 * 1024) {
        cache.totalCostLimit = costLimit
    }

    /// Sizes are rounded up to a step, so small width changes reuse the same decode.
    static func bucket(_ maxPixelSize: Int) -> Int {
        let step = 128
        return max(step, (maxPixelSize + step - 1) / step * step)
    }

    private func key(_ url: URL, _ maxPixelSize: Int) -> NSString {
        "\(Self.bucket(maxPixelSize))|\(url.path)" as NSString
    }

    func cachedImage(at url: URL, maxPixelSize: Int) -> CGImage? {
        cache.object(forKey: key(url, maxPixelSize))?.image
    }

    func image(at url: URL, maxPixelSize: Int) async -> CGImage? {
        if let image = cachedImage(at: url, maxPixelSize: maxPixelSize) { return image }
        let size = Self.bucket(maxPixelSize)
        let decoded = await Task.detached(priority: .userInitiated) {
            DecodedImage(image: Self.decode(url, maxPixelSize: size))
        }.value
        guard let image = decoded.image else { return nil }
        cache.setObject(Entry(image), forKey: key(url, maxPixelSize), cost: image.bytesPerRow * image.height)
        return image
    }

    static func decode(_ url: URL, maxPixelSize: Int) -> CGImage? {
        if SVGImage.isSVG(url) { return SVGImage.image(at: url, maxPixelSize: maxPixelSize) }
        if PDFCover.isPDF(url) { return PDFCover.image(at: url, maxPixelSize: maxPixelSize) }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary) else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
