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

    /// A picture being decoded, and everyone who asked for it meanwhile.
    private struct Decoding {
        let operation: Operation
        var waiting: [UUID: CheckedContinuation<DecodedImage, Never>]
    }

    private let cache = NSCache<NSString, Entry>()
    private let costLimit: Int
    private let decode: @Sendable (URL, Int) -> CGImage?
    private let lock = NSLock()
    private var decoding: [String: Decoding] = [:]
    private let queue = OperationQueue()

    /// macOS keeps a copy of every picture it draws besides, so each counts twice. With less than this, scrolling
    /// back a few screens decodes them all again, which takes more from the battery than it saves in memory.
    /// `decode` is for tests.
    init(costLimit: Int = 128 * 1024 * 1024, decode: @escaping @Sendable (URL, Int) -> CGImage? = { ThumbnailCache.decode($0, maxPixelSize: $1) }) {
        self.costLimit = costLimit
        self.decode = decode
        cache.totalCostLimit = costLimit
        queue.qualityOfService = .userInitiated
        // Leaves cores for the scrolling itself.
        queue.maxConcurrentOperationCount = max(2, ProcessInfo.processInfo.activeProcessorCount / 2)
    }

    /// Sizes are rounded up to a step, so small width changes reuse the same decode.
    static func bucket(_ maxPixelSize: Int) -> Int {
        let step = 128
        return max(step, (maxPixelSize + step - 1) / step * step)
    }

    private func key(_ url: URL, _ maxPixelSize: Int) -> String {
        "\(Self.bucket(maxPixelSize))|\(url.path)"
    }

    func cachedImage(at url: URL, maxPixelSize: Int) -> CGImage? {
        cache.object(forKey: key(url, maxPixelSize) as NSString)?.image
    }

    /// `nil` when it can't be read, or when the task asking is cancelled, as when its card has scrolled away.
    /// Once nobody is waiting for a picture any more it isn't decoded.
    func image(at url: URL, maxPixelSize: Int) async -> CGImage? {
        if let image = cachedImage(at: url, maxPixelSize: maxPixelSize) { return image }
        let key = key(url, maxPixelSize), id = UUID()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                lock.withLock {
                    // Cancelled before it got here, when there was nothing to take back yet.
                    if Task.isCancelled { return continuation.resume(returning: DecodedImage(image: nil)) }
                    if decoding[key] != nil {
                        decoding[key]?.waiting[id] = continuation
                    } else {
                        let operation = operation(for: key, url, Self.bucket(maxPixelSize))
                        decoding[key] = Decoding(operation: operation, waiting: [id: continuation])
                        queue.addOperation(operation)
                    }
                }
            }
        } onCancel: {
            stopWaiting(id, for: key)
        }.image
    }

    private func operation(for key: String, _ url: URL, _ size: Int) -> Operation {
        let operation = BlockOperation()
        // Unowned, as the operation holds on to its block.
        operation.addExecutionBlock { [weak self, unowned operation] in
            guard let self, !operation.isCancelled else { return }
            let image = decode(url, size)
            let waiting = lock.withLock { () -> [CheckedContinuation<DecodedImage, Never>] in
                // Everyone left while it was at work, and someone may have asked afresh since.
                guard decoding[key]?.operation === operation else { return [] }
                return Array(decoding.removeValue(forKey: key)!.waiting.values)
            }
            if let image {
                let cost = image.bytesPerRow * image.height
                // One large original would push out every card's picture.
                if cost <= costLimit / 4 { cache.setObject(Entry(image), forKey: key as NSString, cost: cost) }
            }
            for continuation in waiting { continuation.resume(returning: DecodedImage(image: image)) }
        }
        return operation
    }

    private func stopWaiting(_ id: UUID, for key: String) {
        let continuation = lock.withLock { () -> CheckedContinuation<DecodedImage, Never>? in
            guard let continuation = decoding[key]?.waiting.removeValue(forKey: id) else { return nil }
            if decoding[key]?.waiting.isEmpty == true { decoding.removeValue(forKey: key)?.operation.cancel() }
            return continuation
        }
        continuation?.resume(returning: DecodedImage(image: nil))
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
