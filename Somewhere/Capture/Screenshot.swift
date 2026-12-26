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

/// What to do when a shortcut that needs a permission is pressed: Screen Recording for the screenshot,
/// Accessibility for the quote.
enum PermissionStep: Equatable, Sendable {
    /// Permission is on: go ahead.
    case capture
    /// Never asked before: let macOS show its own prompt, at the moment of first capture.
    case askSystem
    /// Asked before and it is off (denied, revoked, or macOS asking again): explain the fix. The check
    /// for Screen Recording can be wrong, so that is confirmed with ScreenCaptureKit first.
    case explainFix

    static func next(hasAccess: Bool, hasAskedBefore: Bool) -> PermissionStep {
        if hasAccess { return .capture }
        return hasAskedBefore ? .explainFix : .askSystem
    }
}
