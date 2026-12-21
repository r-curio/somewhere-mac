import CoreGraphics
import Foundation

/// One display as the region overlay sees it, in AppKit's global coordinates:
/// points, origin at the bottom-left of the primary display, y going up.
struct CaptureDisplay: Equatable, Sendable {
    /// The `CGDirectDisplayID`, which matches `SCDisplay.displayID` and `NSScreenNumber`.
    var id: CGDirectDisplayID
    var frame: CGRect
    /// Pixels per point: 2 on Retina displays.
    var scale: CGFloat
}

/// A region the user picked, ready to hand to ScreenCaptureKit.
struct CaptureRegion: Equatable, Sendable {
    var display: CaptureDisplay
    /// The selection in AppKit's global coordinates. Always inside `display.frame`.
    var globalRect: CGRect

    /// The selection relative to its display, origin at the display's top-left, y going down,
    /// in points. This is what `SCStreamConfiguration.sourceRect` expects.
    var displayRect: CGRect {
        CaptureGeometry.displayLocalRect(globalRect, in: display.frame)
    }

    /// The size of the captured image in pixels, so Retina captures stay sharp.
    var pixelSize: (width: Int, height: Int) {
        CaptureGeometry.pixelSize(of: globalRect.size, scale: display.scale)
    }
}

/// The arithmetic behind region selection, kept free of windows and screens so it can be tested.
enum CaptureGeometry {
    /// Selections smaller than this on either side are treated as a stray click and cancel.
    static let minimumSide: CGFloat = 4

    /// The rectangle dragged from `start` to `current`, in any direction, clamped to `bounds`.
    /// A selection stays on the display it started on, like the system screenshot tool.
    static func selection(from start: CGPoint, to current: CGPoint, clampedTo bounds: CGRect) -> CGRect {
        func clamp(_ point: CGPoint) -> CGPoint {
            CGPoint(x: min(max(point.x, bounds.minX), bounds.maxX), y: min(max(point.y, bounds.minY), bounds.maxY))
        }
        let a = clamp(start)
        let b = clamp(current)
        return CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
    }

    /// The finished region, or `nil` when the selection is too small to be meant.
    /// The rect is snapped outwards to whole pixels so the capture has no half-pixel blur.
    static func region(for selection: CGRect, on display: CaptureDisplay) -> CaptureRegion? {
        guard selection.width >= minimumSide, selection.height >= minimumSide else { return nil }
        let snapped = snapToPixels(selection, scale: display.scale).intersection(display.frame)
        guard !snapped.isNull, snapped.width >= minimumSide, snapped.height >= minimumSide else { return nil }
        return CaptureRegion(display: display, globalRect: snapped)
    }

    /// Converts a global AppKit rect to one relative to a display's top-left corner.
    static func displayLocalRect(_ rect: CGRect, in displayFrame: CGRect) -> CGRect {
        CGRect(
            x: rect.minX - displayFrame.minX,
            y: displayFrame.maxY - rect.maxY,
            width: rect.width,
            height: rect.height
        )
    }

    static func pixelSize(of size: CGSize, scale: CGFloat) -> (width: Int, height: Int) {
        (Int((size.width * scale).rounded()), Int((size.height * scale).rounded()))
    }

    static func snapToPixels(_ rect: CGRect, scale: CGFloat) -> CGRect {
        let scale = max(scale, 1)
        let minX = (rect.minX * scale).rounded(.down) / scale
        let minY = (rect.minY * scale).rounded(.down) / scale
        let maxX = (rect.maxX * scale).rounded(.up) / scale
        let maxY = (rect.maxY * scale).rounded(.up) / scale
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }
}
