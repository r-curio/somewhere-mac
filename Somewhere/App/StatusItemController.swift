import AppKit
import KeyboardShortcuts
import Observation

/// Somewhere's menu bar icon and its menu. Built in AppKit rather than with SwiftUI's
/// `MenuBarExtra`, whose icon can't take drops: anything dropped on the icon is saved to the Inbox.
@MainActor @Observable
final class StatusItemController: NSObject {
    static let shared = StatusItemController()

    private var statusItem: NSStatusItem?
    private var menu: NSMenu?
    private var isMenuOpen = false
    private var actions: AppActions { .shared }
    private(set) var savePose: WispPose?
    private var animation: Task<Void, Never>?

    /// Puts the icon in the menu bar. Called once the app has finished launching.
    func install() {
        guard statusItem == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            let image = NSImage(resource: .menuBarIcon)
            image.isTemplate = true
            image.accessibilityDescription = "Somewhere"
            button.image = image
            // A view Somewhere owns takes the drops. It moves with the button wherever AppKit
            // puts it, such as onto another display's menu bar.
            let dropView = StatusItemDropView(setTargeted: { [weak button] isTargeted in
                button?.highlight(isTargeted)
            }, click: { [weak button] in
                button?.performClick(nil)
            })
            dropView.frame = button.bounds
            dropView.autoresizingMask = [.width, .height]
            button.addSubview(dropView)
        }
        // The menu isn't set on the item, because macOS would open it by itself, out of sight
        // over a full-screen app. See `openMenu`.
        item.button?.target = self
        item.button?.action = #selector(openMenu)
        menu = makeMenu()
        statusItem = item
    }

    /// Opens the menu under the icon.
    ///
    /// On macOS 27 a menu opened by an app with a Dock icon stays hidden while another app is
    /// full screen, and changing the menu window's collection behaviour doesn't help. Menu bar
    /// apps aren't affected, so Somewhere is one for as long as its menu is open.
    @objc private func openMenu() {
        guard !isMenuOpen, let menu, let button, let window = button.window else { return }
        isMenuOpen = true
        // The window is as tall as the menu bar, and macOS moves it to the display that was clicked.
        let icon = window.convertToScreen(button.convert(button.bounds, to: nil))
        let corner = NSPoint(x: icon.minX, y: window.frame.minY)
        let hidesFromDock = !NSApp.isActive && NSApp.activationPolicy() == .regular
        Task {
            if hidesFromDock {
                NSApp.setActivationPolicy(.accessory)
                // The menu stays hidden if it opens before the window server has caught up.
                try? await Task.sleep(for: .milliseconds(80))
            }
            button.highlight(true)
            // Returns once the menu has closed.
            menu.popUp(positioning: nil, at: corner, in: nil)
            button.highlight(false)
            if hidesFromDock { NSApp.setActivationPolicy(.regular) }
            isMenuOpen = false
        }
    }

    /// The menu bar button, once installed.
    var button: NSStatusBarButton? { statusItem?.button }

    /// A burst of saves shares one gesture. Leave the button and its drop target in place.
    func celebrateSave() {
        guard animation == nil, let button, let still = button.image,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        animation = Task { [weak self, weak button] in
            let start = CACurrentMediaTime()
            let motion = WispPose.save
            while !Task.isCancelled, let self, let button, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                let elapsed = CACurrentMediaTime() - start
                guard elapsed < motion.duration else { break }
                let pose = motion.value(time: elapsed)
                self.savePose = pose
                button.image = pose.menuImage(size: still.size)
                try? await Task.sleep(for: .milliseconds(16))
            }
            guard !Task.isCancelled else { return }
            button?.image = still
            self?.savePose = nil
            self?.animation = nil
        }
    }

    /// Takes the icon out of the menu bar. Used by tests.
    func uninstall() {
        animation?.cancel()
        animation = nil
        savePose = nil
        if let statusItem { NSStatusBar.system.removeStatusItem(statusItem) }
        statusItem = nil
        menu = nil
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(ActionMenuItem(String(localized: "Open library")) { [actions] in
            actions.perform(.openLibrary)
        })

        let capture = ActionMenuItem(String(localized: "New capture")) { [actions] in
            actions.perform(.showCapturePanel)
        }
        capture.setShortcut(for: SomewhereShortcut.capturePanel.name)
        menu.addItem(capture)

        let screenshot = ActionMenuItem(String(localized: "Take screenshot")) { [actions] in
            actions.perform(.takeScreenshot)
        }
        screenshot.setShortcut(for: SomewhereShortcut.screenshot.name)
        menu.addItem(screenshot)

        menu.addItem(ActionMenuItem(String(localized: "Settings…"), keyEquivalent: ",") { [actions] in
            actions.perform(.openSettings)
        })

        #if DEBUG
        menu.addItem(ActionMenuItem("Design gallery") {
            DesignGalleryWindow.show()
        })
        #endif

        menu.addItem(ActionMenuItem(String(localized: "Quit Somewhere"), keyEquivalent: "q") {
            NSApplication.shared.terminate(nil)
        })
        return menu
    }
}

/// Sits over the menu bar button and saves anything dropped on it to the Inbox.
///
/// It stays hit-testable, because AppKit finds a drop's destination by hit testing, and
/// hands clicks on to the button so the menu still opens. Accessibility sees only the button.
@MainActor
final class StatusItemDropView: NSView {
    private let setTargeted: (Bool) -> Void
    private let click: () -> Void
    private let importDrop: (NSPasteboard) -> Void

    init(
        setTargeted: @escaping (Bool) -> Void,
        click: @escaping () -> Void,
        importDrop: @escaping (NSPasteboard) -> Void = { pasteboard in
            DropImporter.importContents(of: pasteboard, to: .inbox, acceptsPromises: true)
        }
    ) {
        self.setTargeted = setTargeted
        self.click = click
        self.importDrop = importDrop
        super.init(frame: .zero)
        setAccessibilityElement(false)
        registerForDraggedTypes(PasteboardReader.acceptedTypes)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override func mouseDown(with event: NSEvent) {
        click()
    }

    override func rightMouseDown(with event: NSEvent) {
        click()
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        dragOperation(for: sender)
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        dragOperation(for: sender)
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        setTargeted(false)
    }

    override func draggingEnded(_ sender: NSDraggingInfo) {
        setTargeted(false)
    }

    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let canRead = PasteboardReader.canRead(sender.draggingPasteboard)
        if !canRead { setTargeted(false) }
        return canRead
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        setTargeted(false)
        importDrop(sender.draggingPasteboard)
        return true
    }

    private func dragOperation(for sender: NSDraggingInfo) -> NSDragOperation {
        let canRead = PasteboardReader.canRead(sender.draggingPasteboard)
        setTargeted(canRead)
        return canRead ? .copy : []
    }
}

/// A menu item that runs a closure.
private final class ActionMenuItem: NSMenuItem {
    private let handler: @MainActor @Sendable () -> Void

    init(_ title: String, keyEquivalent: String = "", handler: @escaping @MainActor @Sendable () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: keyEquivalent)
        target = self
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    @objc private func run() {
        // Menu actions arrive on the main thread.
        let handler = self.handler
        MainActor.assumeIsolated { handler() }
    }
}
