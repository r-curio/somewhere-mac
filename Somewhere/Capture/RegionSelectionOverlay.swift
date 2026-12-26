import AppKit

/// Covers every display with a dimmed, borderless window and lets the user drag out a region.
/// Esc, a right click, or switching away cancels. A selection stays on the display it started on.
@MainActor
final class RegionSelectionOverlay {
    static let dim = NSColor.black.withAlphaComponent(0.25)

    private var windows: [OverlayWindow] = []
    private var continuation: CheckedContinuation<CaptureRegion?, Never>?
    private var resignObserver: NSObjectProtocol?

    /// Shows the overlay and waits for a region, or `nil` if the user cancels.
    func selectRegion() async -> CaptureRegion? {
        await withCheckedContinuation { continuation in
            self.continuation = continuation
            show()
        }
    }

    private func show() {
        let displays = NSScreen.screens.compactMap(CaptureDisplay.init(screen:))
        guard !displays.isEmpty else {
            finish(with: nil)
            return
        }

        windows = displays.map { display in
            let window = OverlayWindow(display: display)
            window.selectionView.onFinish = { [weak self] region in self?.finish(with: region) }
            window.selectionView.onSelectionStarted = { [weak self] display in
                self?.windows.forEach { $0.selectionView.isLocked = $0.display.id != display.id }
            }
            return window
        }

        // Non-activating panels take keys (for Esc) without pulling Somewhere to the front,
        // so the app the user was in stays active underneath.
        for window in windows {
            window.orderFrontRegardless()
        }
        let mouse = NSEvent.mouseLocation
        let start = windows.first { $0.frame.contains(mouse) } ?? windows[0]
        start.makeKey()
        NSCursor.crosshair.set()

        resignObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.finish(with: nil) }
        }
    }

    private func finish(with region: CaptureRegion?) {
        guard let continuation else { return }
        self.continuation = nil
        if let resignObserver {
            NotificationCenter.default.removeObserver(resignObserver)
        }
        resignObserver = nil
        for window in windows {
            window.orderOut(nil)
        }
        windows = []
        NSCursor.arrow.set()
        continuation.resume(returning: region)
    }
}

extension CaptureDisplay {
    @MainActor
    init?(screen: NSScreen) {
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            return nil
        }
        self.init(id: CGDirectDisplayID(number.uint32Value), frame: screen.frame, scale: screen.backingScaleFactor)
    }
}

private final class OverlayWindow: NSPanel {
    let display: CaptureDisplay
    let selectionView: RegionSelectionView

    init(display: CaptureDisplay) {
        self.display = display
        selectionView = RegionSelectionView(display: display)
        super.init(contentRect: display.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .screenSaver
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = false
        acceptsMouseMovedEvents = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        contentView = selectionView
        setFrame(display.frame, display: false)
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

private final class RegionSelectionView: NSView {
    let display: CaptureDisplay
    var onFinish: ((CaptureRegion?) -> Void)?
    var onSelectionStarted: ((CaptureDisplay) -> Void)?
    /// Set on every other display once a drag starts, so only one selection is drawn.
    var isLocked = false

    private var start: CGPoint?
    private var selection: CGRect?

    init(display: CaptureDisplay) {
        self.display = display
        super.init(frame: CGRect(origin: .zero, size: display.frame.size))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.activeAlways, .inVisibleRect, .cursorUpdate, .mouseEnteredAndExited, .mouseMoved],
            owner: self
        ))
    }

    override func cursorUpdate(with event: NSEvent) { NSCursor.crosshair.set() }
    override func mouseEntered(with event: NSEvent) {
        NSCursor.crosshair.set()
        if !isLocked { window?.makeKey() }
    }
    override func mouseMoved(with event: NSEvent) { NSCursor.crosshair.set() }

    override func mouseDown(with event: NSEvent) {
        guard !isLocked else { return }
        let point = globalPoint(for: event)
        start = point
        selection = CGRect(origin: point, size: .zero)
        onSelectionStarted?(display)
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start else { return }
        selection = CaptureGeometry.selection(from: start, to: globalPoint(for: event), clampedTo: display.frame)
        NSCursor.crosshair.set()
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard let start else { return }
        let rect = CaptureGeometry.selection(from: start, to: globalPoint(for: event), clampedTo: display.frame)
        self.start = nil
        selection = nil
        onFinish?(CaptureGeometry.region(for: rect, on: display))
    }

    override func rightMouseDown(with event: NSEvent) { onFinish?(nil) }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // Esc
            onFinish?(nil)
        } else {
            super.keyDown(with: event)
        }
    }

    override func cancelOperation(_ sender: Any?) { onFinish?(nil) }

    override func draw(_ dirtyRect: NSRect) {
        RegionSelectionOverlay.dim.setFill()
        bounds.fill()

        guard let selection else { return }
        let local = selection.offsetBy(dx: -display.frame.minX, dy: -display.frame.minY)
        NSColor.clear.setFill()
        local.fill(using: .copy)

        let outline = NSBezierPath(rect: local.insetBy(dx: 0.5, dy: 0.5))
        outline.lineWidth = SomewhereStroke.hairline
        SomewherePalette.onDark.nsColor.setStroke()
        outline.stroke()
    }

    private func globalPoint(for event: NSEvent) -> CGPoint {
        guard let window else { return event.locationInWindow }
        return window.convertPoint(toScreen: event.locationInWindow)
    }
}
