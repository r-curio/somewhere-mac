import AppKit

/// Keeps the window's close, minimise and zoom buttons level with the toolbar, where the design
/// has them. macOS has no setting for this and puts them back whenever it lays out the title
/// bar, so they are placed again after each change to its frame.
@MainActor
final class WindowButtonPlacement {
    private weak var window: NSWindow?
    private nonisolated(unsafe) var observers: [NSObjectProtocol] = []
    private var isPlacing = false
    /// The first button's left edge, which moves as the sidebar folds.
    var leading: CGFloat { didSet { if leading != oldValue { place() } } }

    init(window: NSWindow, leading: CGFloat = LibraryMetrics.windowButtonsLeading) {
        self.window = window
        self.leading = leading
        let center = NotificationCenter.default
        let again: @Sendable (Notification) -> Void = { [weak self] _ in MainActor.assumeIsolated { self?.place() } }
        for name in [NSWindow.didResizeNotification, NSWindow.didExitFullScreenNotification, NSWindow.didBecomeKeyNotification] {
            observers.append(center.addObserver(forName: name, object: window, queue: nil, using: again))
        }
        // The title bar too: changing the theme moves it without moving the buttons inside it.
        let close = window.standardWindowButton(.closeButton)
        for case let view? in [close, close?.superview?.superview] {
            view.postsFrameChangedNotifications = true
            observers.append(center.addObserver(forName: NSView.frameDidChangeNotification, object: view, queue: nil, using: again))
        }
        place()
    }

    deinit {
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
    }

    func place() {
        guard
            !isPlacing, let window, !window.styleMask.contains(.fullScreen),
            let close = window.standardWindowButton(.closeButton), let bar = close.superview, let container = bar.superview
        else { return }
        isPlacing = true
        defer { isPlacing = false }
        // As tall as it takes for the buttons to sit in its middle, so clicks still reach them.
        let height = LibraryMetrics.windowButtonsCentre * 2
        container.frame = NSRect(x: 0, y: window.frame.height - height, width: window.frame.width, height: height)
        for (index, kind) in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].enumerated() {
            guard let button = window.standardWindowButton(kind) else { continue }
            let centre = leading + SomewhereSpacing.s3 / 2 + LibraryMetrics.windowButtonStep * CGFloat(index)
            button.setFrameOrigin(NSPoint(x: centre - button.frame.width / 2, y: (bar.frame.height - button.frame.height) / 2))
        }
    }
}
