import AppKit
import QuartzCore
import SwiftUI

/// The moving archive box. `headroom` is the space above it that things fall through.
struct ArchiveBox: NSViewRepresentable {
    /// Room at each side for prints that swing wide as they fall.
    static let sway: CGFloat = 56

    var scale: CGFloat
    var headroom: CGFloat
    /// Shows the finished picture and nothing moves.
    var isStill: Bool
    /// Starts with everything landed, for a box that has been seen already.
    var hasLanded: Bool

    func makeNSView(context: Context) -> ArchiveBoxView { ArchiveBoxView(motion: hasLanded ? .still : ArchiveBoxMotion()) }

    func updateNSView(_ view: ArchiveBoxView, context: Context) {
        view.show(scale: scale, headroom: headroom, isStill: isStill)
    }
}

/// Draws the box on the display's beat, and only while there is something to move and someone to
/// see it: it stops once the prints rest, and while the window is hidden, covered or minimised.
final class ArchiveBoxView: NSView {
    private(set) var motion: ArchiveBoxMotion
    private var scale: CGFloat = 1
    private var headroom: CGFloat = 0
    private var isStill = false
    private var link: CADisplayLink?
    private var lastFrame: CFTimeInterval?

    /// Whether frames are being drawn.
    var isRunning: Bool { link.map { !$0.isPaused } ?? false }

    init(motion: ArchiveBoxMotion = ArchiveBoxMotion()) {
        self.motion = motion
        super.init(frame: .zero)
        wantsLayer = true
        // Things fall from behind the toolbar, not across it.
        clipsToBounds = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        // A picture only. The title says what there is to say.
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }
    /// Clicks and drops go to what is underneath.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func show(scale: CGFloat, headroom: CGFloat, isStill: Bool) {
        guard (scale, headroom, isStill) != (self.scale, self.headroom, self.isStill) else { return }
        if isStill != self.isStill { motion = .still }
        self.scale = scale
        self.headroom = headroom
        self.isStill = isStill
        needsDisplay = true
        updateLink()
    }

    // MARK: - Frames

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        link?.invalidate()
        link = nil
        for name in [NSWindow.didChangeOcclusionStateNotification, NSWindow.didResignKeyNotification] {
            NotificationCenter.default.removeObserver(self, name: name, object: nil)
        }
        guard let newWindow else { return }
        NotificationCenter.default.addObserver(
            self, selector: #selector(visibilityChanged), name: NSWindow.didChangeOcclusionStateNotification, object: newWindow)
        NotificationCenter.default.addObserver(
            self, selector: #selector(pointerLost), name: NSWindow.didResignKeyNotification, object: newWindow)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateLink()
    }

    @objc private func visibilityChanged() { updateLink() }
    /// No exit arrives for a pointer that was over the box when the window lost the keyboard.
    @objc private func pointerLost() { hover(false) }

    private func updateLink() {
        let runs = !isStill && !motion.isAtRest && window?.occlusionState.contains(.visible) == true
        guard runs != isRunning else { return }
        // Time spent hidden or at rest is not time the animation has missed.
        lastFrame = nil
        if runs, link == nil {
            link = displayLink(target: FrameTarget(self), selector: #selector(FrameTarget.frame))
            link?.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
            link?.add(to: .main, forMode: .common)
        }
        link?.isPaused = !runs
    }

    func nextFrame(at time: CFTimeInterval) {
        // A slow frame is drawn late, not skipped over.
        if let lastFrame { motion.advance(by: min(0.05, max(0, time - lastFrame))) }
        lastFrame = time
        needsDisplay = true
        updateLink()
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext, scale > 0 else { return }
        let frame = ArchiveBoxArt.frame
        context.translateBy(x: bounds.midX, y: headroom)
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -frame.midX, y: -frame.minY)
        ArchiveBoxArt(context: context, lineScale: max(1, 0.7 / scale)).draw { motion.pose(of: $0, headroom: headroom / scale) }
    }

    // MARK: - Pointer

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.activeInKeyWindow, .inVisibleRect, .mouseEnteredAndExited, .mouseMoved], owner: self
        ))
    }

    override func mouseEntered(with event: NSEvent) { pointerMoved(event) }
    override func mouseMoved(with event: NSEvent) { pointerMoved(event) }
    override func mouseExited(with event: NSEvent) { hover(false) }

    private func pointerMoved(_ event: NSEvent) {
        hover(hoverArea.contains(convert(event.locationInWindow, from: nil)))
    }

    /// The box, and the air above it while the prints are there.
    private var hoverArea: CGRect {
        let art = ArchiveBoxArt.frame, side: CGFloat = 17, top: CGFloat = motion.isLifted ? -24 : 182, bottom: CGFloat = 437
        return CGRect(
            x: bounds.midX - (art.width / 2 + side) * scale, y: headroom + top * scale,
            width: (art.width + side * 2) * scale, height: (bottom - top) * scale
        )
    }

    func hover(_ isOver: Bool) {
        guard !isStill else { return }
        motion.hover(isOver)
        updateLink()
    }
}

/// Keeps the display link, which holds on to its target, from keeping the view alive.
@MainActor
private final class FrameTarget: NSObject {
    private weak var view: ArchiveBoxView?

    init(_ view: ArchiveBoxView) { self.view = view }

    @objc func frame(_ link: CADisplayLink) { view?.nextFrame(at: link.targetTimestamp) }
}
