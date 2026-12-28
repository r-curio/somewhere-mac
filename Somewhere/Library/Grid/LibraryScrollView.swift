import SwiftUI

/// Use the same scrollbar in the library panes without changing how their content scrolls.
struct LibraryScrollView<Content: View>: View {
    /// For small lists such as menus: the scrollbar floats over the edge and fades when idle, even with a
    /// mouse connected, when macOS would otherwise keep a track beside the content.
    var floats = false
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView {
            content().background(ScrollerInstaller(floats: floats))
        }
    }
}

/// Attach to the enclosing scroll view only. Text fields keep their own scrollbars.
private struct ScrollerInstaller: NSViewRepresentable {
    let floats: Bool

    final class Anchor: NSView {
        var floats = false

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window != nil, let scroll = enclosingScrollView, !(scroll.verticalScroller is LibraryScroller) else { return }
            // NSScroller takes its orientation from the initial frame. AppKit sizes it after installation.
            scroll.verticalScroller = LibraryScroller(frame: NSRect(x: 0, y: 0, width: 1, height: 2))
            if floats { scroll.scrollerStyle = .overlay }
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    func makeNSView(context: Context) -> Anchor {
        let anchor = Anchor()
        anchor.floats = floats
        return anchor
    }

    func updateNSView(_ view: Anchor, context: Context) {}
}

/// Draw inside the full native hit area. AppKit handles fading, tracking, paging and accessibility.
final class LibraryScroller: NSScroller {
    override class var isCompatibleWithOverlayScrollers: Bool { true }

    private var hovering = false { didSet { needsDisplay = true } }
    private var dragging = false { didSet { needsDisplay = true } }
    private lazy var hoverArea = NSTrackingArea(
        rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self
    )

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil, !trackingAreas.contains(hoverArea) { addTrackingArea(hoverArea) }
        if window == nil { hovering = false }
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        if event.trackingArea === hoverArea { hovering = true }
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        if event.trackingArea === hoverArea { hovering = false }
    }

    override func trackKnob(with event: NSEvent) {
        dragging = true
        defer { dragging = false }
        super.trackKnob(with: event)
    }

    override func drawKnobSlot(in slotRect: NSRect, highlight flag: Bool) {
        guard isEnabled, hovering || dragging else { return }
        fillCapsule(in: slotRect.insetBy(dx: 0, dy: 3), width: 9, color: SomewherePalette.textMuted.nsColor.withAlphaComponent(0.07))
    }

    override func drawKnob() {
        guard isEnabled else { return }
        let highContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        let opacity: CGFloat = highContrast ? 1 : hovering ? 0.75 : 0.42
        let color = dragging ? SomewhereTheme.daylight.fill.nsColor : SomewherePalette.textMuted.nsColor.withAlphaComponent(opacity)
        fillCapsule(in: rect(for: .knob), width: hovering || dragging || highContrast ? 7 : 5, color: color)
    }

    private func fillCapsule(in part: NSRect, width: CGFloat, color: NSColor) {
        guard !part.isEmpty else { return }
        let frame = NSRect(x: bounds.midX - width / 2, y: part.minY, width: width, height: part.height)
        color.setFill()
        NSBezierPath(roundedRect: frame, xRadius: width / 2, yRadius: width / 2).fill()
    }
}
