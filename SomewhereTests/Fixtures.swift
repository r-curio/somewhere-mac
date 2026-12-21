import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// A fresh temporary folder per test, removed when the test's suite instance goes away.
final class TemporaryFolder {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory
            .appending(path: "SomewhereTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }
}

enum Fixtures {
    enum FixtureError: Error {
        case couldNotCreate
    }

    static func makeCGImage(width: Int, height: Int, alpha: Bool = false) throws -> CGImage {
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: (alpha ? CGImageAlphaInfo.premultipliedLast : .noneSkipLast).rawValue
        ) else {
            throw FixtureError.couldNotCreate
        }
        context.setFillColor(CGColor(red: 0.9, green: 0.6, blue: 0.2, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width / 2, height: height))
        guard let image = context.makeImage() else { throw FixtureError.couldNotCreate }
        return image
    }

    static func writeImage(width: Int, height: Int, alpha: Bool = false, type: UTType = .png, to url: URL) throws {
        try writeImages([makeCGImage(width: width, height: height, alpha: alpha)], type: type, to: url)
    }

    static func writeGIF(width: Int, height: Int, frames: Int = 3, to url: URL) throws {
        let images = try (0..<frames).map { _ in try makeCGImage(width: width, height: height) }
        try writeImages(images, type: .gif, to: url)
    }

    /// Pages of 200 by 400 points, each with a block of colour.
    static func writePDF(pages: Int, to url: URL) throws {
        var box = CGRect(x: 0, y: 0, width: 200, height: 400)
        guard let context = CGContext(url as CFURL, mediaBox: &box, nil) else { throw FixtureError.couldNotCreate }
        for _ in 0..<pages {
            context.beginPDFPage(nil)
            context.setFillColor(CGColor(red: 0.2, green: 0.4, blue: 0.8, alpha: 1))
            context.fill(CGRect(x: 20, y: 200, width: 160, height: 160))
            context.endPDFPage()
        }
        context.closePDF()
    }

    private static func writeImages(_ images: [CGImage], type: UTType, to url: URL) throws {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, images.count, nil) else {
            throw FixtureError.couldNotCreate
        }
        for image in images {
            CGImageDestinationAddImage(destination, image, nil)
        }
        guard CGImageDestinationFinalize(destination) else { throw FixtureError.couldNotCreate }
    }

    /// A one-second H.264 movie of a flat colour.
    static func writeMovie(width: Int = 320, height: Int = 240, fileType: AVFileType = .mov, to url: URL) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: fileType)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? FixtureError.couldNotCreate }
        writer.startSession(atSourceTime: .zero)

        let frameCount = 10
        for frame in 0..<frameCount {
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(for: .milliseconds(10))
            }
            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, nil, &buffer)
            guard let buffer else { throw FixtureError.couldNotCreate }
            CVPixelBufferLockBaseAddress(buffer, [])
            if let base = CVPixelBufferGetBaseAddress(buffer) {
                memset(base, 0x80, CVPixelBufferGetDataSize(buffer))
            }
            CVPixelBufferUnlockBaseAddress(buffer, [])
            guard adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: CMTimeScale(frameCount))) else {
                throw writer.error ?? FixtureError.couldNotCreate
            }
        }
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? FixtureError.couldNotCreate }
    }

    /// Width and height of the image at `url`, or `nil` if it can't be read.
    static func pixelSize(of url: URL) -> (width: Int, height: Int)? {
        guard
            let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? Int,
            let height = properties[kCGImagePropertyPixelHeight] as? Int
        else {
            return nil
        }
        return (width, height)
    }
}
