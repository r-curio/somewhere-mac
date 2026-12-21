import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The app that was in front when the user pressed the screenshot shortcut.
struct FrontmostApp: Equatable, Sendable {
    var name: String?
    var bundleID: String?
}

/// Builds and writes screenshot items, kept apart from the screen so it can be tested.
enum Screenshot {
    /// A new screenshot item for the Inbox. Somewhere itself is never recorded as the source:
    /// when Somewhere was in front, the screenshot has no source app.
    static func makeItem(source app: FrontmostApp?, ownBundleID: String?, now: Date = .now) -> Item {
        var source = ItemSource()
        if let app, app.bundleID == nil || app.bundleID != ownBundleID {
            source = ItemSource(appName: app.name, bundleID: app.bundleID)
        }
        return Item(type: .screenshot, inInbox: true, source: source, createdAt: now)
    }

    /// Writes the capture as a PNG. The DPI records the display's scale, so a Retina
    /// capture opens at the size it was on screen.
    static func writePNG(_ image: CGImage, scale: CGFloat, to url: URL) throws {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw ScreenshotError.couldNotWrite
        }
        let dpi = 72 * max(scale, 1)
        let properties: [CFString: Any] = [
            kCGImagePropertyDPIWidth: dpi,
            kCGImagePropertyDPIHeight: dpi,
        ]
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw ScreenshotError.couldNotWrite }
    }
}

enum ScreenshotError: Error {
    case couldNotWrite
    case displayNotFound
}

/// What to do when the screenshot shortcut is pressed, given the Screen Recording permission.
enum ScreenRecordingStep: Equatable, Sendable {
    /// Permission is on: show the region overlay.
    case capture
    /// Never asked before: let macOS show its own prompt, at the moment of first capture.
    case askSystem
    /// Asked before and the preflight check says off: confirm with ScreenCaptureKit, then
    /// explain the fix if it really is off (denied, revoked, or macOS asking again).
    case explainFix

    static func next(hasAccess: Bool, hasAskedBefore: Bool) -> ScreenRecordingStep {
        if hasAccess { return .capture }
        return hasAskedBefore ? .explainFix : .askSystem
    }
}
