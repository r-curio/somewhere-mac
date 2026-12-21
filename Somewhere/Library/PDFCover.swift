import CoreGraphics
import Foundation

/// The first page of a PDF, which stands in for the whole of it in the grid.
enum PDFCover {
    static func isPDF(_ url: URL) -> Bool {
        url.pathExtension.lowercased() == "pdf"
    }

    /// The page's size in points, the way it is displayed.
    static func pixelSize(of url: URL) -> PixelSize? {
        guard let size = firstPage(of: url)?.size else { return nil }
        return PixelSize(width: max(1, Int(size.width.rounded())), height: max(1, Int(size.height.rounded())))
    }

    /// Drawn on white so its longest side is `maxPixelSize`.
    static func image(at url: URL, maxPixelSize: Int) -> CGImage? {
        guard let (page, size) = firstPage(of: url) else { return nil }
        let scale = CGFloat(maxPixelSize) / max(size.width, size.height)
        let width = max(1, Int((size.width * scale).rounded()))
        let height = max(1, Int((size.height * scale).rounded()))
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.interpolationQuality = .high
        context.scaleBy(x: CGFloat(width) / size.width, y: CGFloat(height) / size.height)
        context.concatenate(page.getDrawingTransform(.cropBox, rect: CGRect(origin: .zero, size: size), rotate: 0, preserveAspectRatio: true))
        context.drawPDFPage(page)
        return context.makeImage()
    }

    /// `nil` for one that is damaged, or locked with a password.
    private static func firstPage(of url: URL) -> (page: CGPDFPage, size: CGSize)? {
        guard let document = CGPDFDocument(url as CFURL), document.isUnlocked, let page = document.page(at: 1) else { return nil }
        let box = page.getBoxRect(.cropBox)
        let sides = 1.0...100_000.0
        guard sides.contains(box.width), sides.contains(box.height) else { return nil }
        let isTurned = page.rotationAngle % 180 != 0
        return (page, isTurned ? CGSize(width: box.height, height: box.width) : box.size)
    }
}
