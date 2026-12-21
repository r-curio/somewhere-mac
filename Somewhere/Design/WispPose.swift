import SwiftUI

/// One save, in the menu bar artwork's 124-unit coordinate space. The sidebar and
/// the status button sample the same pose, even when the library isn't in front.
struct WispPose: Equatable, Sendable {
    var drop = 0.0
    var height = 1.0
    var tilt = 0.0
    var eyesOpen = 1.0

    // Duck and blink, lift the bookmark, then settle back into the still mark.
    @MainActor static let save = KeyframeTimeline(initialValue: WispPose()) {
        KeyframeTrack(\.drop) {
            CubicKeyframe(7, duration: 0.14)
            CubicKeyframe(-5, duration: 0.2)
            CubicKeyframe(3, duration: 0.2)
            CubicKeyframe(0, duration: 0.22)
        }
        KeyframeTrack(\.height) {
            CubicKeyframe(0.84, duration: 0.14)
            CubicKeyframe(0.95, duration: 0.2)
            CubicKeyframe(0.93, duration: 0.2)
            CubicKeyframe(1, duration: 0.22)
        }
        KeyframeTrack(\.tilt) {
            CubicKeyframe(6, duration: 0.14)
            CubicKeyframe(-14, duration: 0.2)
            CubicKeyframe(5, duration: 0.2)
            CubicKeyframe(0, duration: 0.22)
        }
        KeyframeTrack(\.eyesOpen) {
            LinearKeyframe(1, duration: 0.07)
            CubicKeyframe(0.08, duration: 0.06)
            CubicKeyframe(1, duration: 0.09)
        }
    }

    // The menu bar silhouette, split at the grip. Keep the hand on the corner
    // as the bookmark pivots. Each eye closes around its own centre.
    private static let body = Path("""
        7.9 90 m 16 85.7 21.3 77.6 22.8 62.5 c 24.9 40.8 40.2 24.6 58.1 24.6 c
        71 24.6 81.8 31.8 86 44.5 c 90 39 97 39 97 45.8 c 99 49.2 96.2 52.5 93.1 53.8 c
        92.4 57.1 90.6 59.1 q 92.8 74.3 89.2 94.1 84.4 100.9 c 79.4 108.3 71.8 109 65 103.1 c
        61 99.2 57 103 q 50.6 109.1 42 110.7 35.5 101.4 c 32.7 97.1 27.4 99.4 q
        20.4 102 13.3 101 7.3 93.8 c 5.3 91.4 7.9 90 q h
        """)!
    private static let bookmark = Path("87 46 m 93 11 l 93.5 7 97 8 q 115 11 l 118 11.5 117.5 15 q 111 49 l 102 35 l h")!
    private static let leftEye = Path("57 39 m 48 35 41 45 44 56 c 47 66 57 66 61 58 c 64 52 61 45 q 61 53 52 53 52 46 c 52 41 57 39 q h")!
    private static let rightEye = Path("78 34 m 69 29 62 38 65 48 c 68 58 77 58 81 51 c 84 45 81 39 q 82 46 73 46 73 40 c 73 35 78 34 q h")!

    func silhouette(side: CGFloat) -> Path {
        let grip = CGAffineTransform(translationX: 91, y: 43)
            .rotated(by: tilt * .pi / 180).translatedBy(x: -91, y: -43)
        func blink(at y: CGFloat) -> CGAffineTransform {
            CGAffineTransform(translationX: 0, y: y * (1 - eyesOpen)).scaledBy(x: 1, y: eyesOpen)
        }
        var figure = Self.body.union(Self.bookmark.applying(grip))
        figure.addPath(Self.leftEye, transform: blink(at: 51))
        figure.addPath(Self.rightEye, transform: blink(at: 45))
        return figure.applying(CGAffineTransform(scaleX: side / 124, y: side / 124)
            .translatedBy(x: 2, y: drop + 60 * (1 - height)).scaledBy(x: 1, y: height))
    }

    func menuImage(size: NSSize) -> NSImage {
        let image = NSImage(size: size, flipped: true) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.addPath(silhouette(side: rect.width).cgPath)
            context.fillPath(using: .evenOdd)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Somewhere"
        return image
    }
}
