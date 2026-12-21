import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Makes the `thumbnail.jpg` shown in the grid, from an image, a GIF or video (first frame) or a PDF (first page).
enum Thumbnailer {
    /// Longest side in pixels. Enough for a wide grid column on a Retina display.
    static let maxPixelSize = 800

    enum ThumbnailError: Error {
        case unsupportedType
        case unreadable
        case writeFailed
    }

    /// Whether a thumbnail can be made from the file at `url`, judged by its extension.
    static func canMakeThumbnail(from url: URL) -> Bool {
        guard let type = UTType(filenameExtension: url.pathExtension) else { return false }
        return type.conforms(to: .image) || type.conforms(to: .movie) || type.conforms(to: .pdf)
    }

    static func makeThumbnail(from source: URL, to destination: URL, maxPixelSize: Int = maxPixelSize) async throws {
        guard let type = UTType(filenameExtension: source.pathExtension) else {
            throw ThumbnailError.unsupportedType
        }
        let image: CGImage
        if SVGImage.isSVG(source) {
            guard let drawing = SVGImage.image(at: source, maxPixelSize: maxPixelSize) else { throw ThumbnailError.unreadable }
            image = drawing
        } else if type.conforms(to: .pdf) {
            guard let page = PDFCover.image(at: source, maxPixelSize: maxPixelSize) else { throw ThumbnailError.unreadable }
            image = page
        } else if type.conforms(to: .image) {
            image = try imageThumbnail(from: source, maxPixelSize: maxPixelSize)
        } else if type.conforms(to: .movie) {
            image = try await videoThumbnail(from: source, maxPixelSize: maxPixelSize)
        } else {
            throw ThumbnailError.unsupportedType
        }
        try writeJPEG(flattened(image), to: destination)
    }

    private static func imageThumbnail(from url: URL, maxPixelSize: Int) throws -> CGImage {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        guard
            let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else {
            throw ThumbnailError.unreadable
        }
        return image
    }

    private static func videoThumbnail(from url: URL, maxPixelSize: Int) async throws -> CGImage {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: maxPixelSize, height: maxPixelSize)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 1, preferredTimescale: 600)
        return try await generator.image(at: .zero).image
    }

    /// A site's icon, small, with its transparency kept.
    static func makeIcon(from source: URL, to destination: URL, pixelSize: Int = 64) throws {
        guard let image = ThumbnailCache.decode(source, maxPixelSize: pixelSize) else { throw ThumbnailError.unreadable }
        guard let file = CGImageDestinationCreateWithURL(destination as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw ThumbnailError.writeFailed
        }
        CGImageDestinationAddImage(file, image, nil)
        guard CGImageDestinationFinalize(file) else { throw ThumbnailError.writeFailed }
    }

    /// JPEG has no alpha, so transparent pixels are drawn onto white, matching Somewhere's page.
    private static func flattened(_ image: CGImage) throws -> CGImage {
        guard image.alphaInfo != .none, image.alphaInfo != .noneSkipLast, image.alphaInfo != .noneSkipFirst else {
            return image
        }
        let rect = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        guard let context = CGContext(
            data: nil,
            width: image.width,
            height: image.height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else {
            throw ThumbnailError.writeFailed
        }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(rect)
        context.draw(image, in: rect)
        guard let result = context.makeImage() else { throw ThumbnailError.writeFailed }
        return result
    }

    private static func writeJPEG(_ image: CGImage, to url: URL) throws {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw ThumbnailError.writeFailed
        }
        let properties: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.8]
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw ThumbnailError.writeFailed }
    }
}
