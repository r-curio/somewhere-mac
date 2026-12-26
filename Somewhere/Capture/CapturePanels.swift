import AppKit
import SwiftUI

/// What Somewhere shows after a capture or a drop. Save confirmations and errors are macOS
/// notifications (`SaveNotifier`). Its floating panels, for permissions and capturing
/// (`CapturePanel`), keep the standard macOS window shadow and have no border, per the design rules.
@MainActor
enum CapturePanels {
    private static var permissionPanel: NSPanel?

    // MARK: - Save confirmations

    /// Give immediate feedback even if the user has turned off notification banners.
    static func showSaved(thumbnail: CGImage?, place: SavedPlace = .inbox) {
        StatusItemController.shared.celebrateSave()
        SaveNotifier.shared.post(.saved(place), thumbnail: thumbnail)
    }

    static func showFailed() {
        showMessage(String(localized: "Couldn’t save the screenshot"))
    }

    /// Says why something wasn't saved, as a macOS notification.
    static func showMessage(_ message: String) {
        SaveNotifier.shared.post(.problem(message))
    }

    // MARK: - Permissions

    /// Explains how to turn Screen Recording back on, with a button straight to the right pane.
    static func showScreenRecordingOff() {
        showPermissionOff(String(localized: "Turn on Somewhere in Screen Recording to take screenshots")) {
            // Puts Somewhere back in the Screen Recording list if it was reset, so there is a
            // switch to turn on. Done after the panel closes, so it can't cover a macOS prompt.
            ScreenRecordingPermission.request()
            NSWorkspace.shared.open(ScreenRecordingPermission.settingsURL)
        }
    }

    /// The same for Accessibility, which the save-quote shortcut needs.
    static func showAccessibilityOff() {
        // macOS 27 renamed the page. It still has one called Accessibility, which is something else.
        let message = if #available(macOS 27, *) {
            String(localized: "Turn on Somewhere in Device Control and Data Access to save selected text")
        } else {
            String(localized: "Turn on Somewhere in Accessibility to save selected text")
        }
        showPermissionOff(message) {
            // For the same reason.
            AccessibilityPermission.request()
            NSWorkspace.shared.open(AccessibilityPermission.settingsURL)
        }
    }

    private static func showPermissionOff(_ message: String, openSettings: @escaping () -> Void) {
        permissionPanel?.orderOut(nil)
        let panel = floatingPanel(content: PermissionOffView(
            message: message,
            openSettings: {
                closePermissionPanel()
                openSettings()
            },
            dismiss: { closePermissionPanel() }
        ), canBecomeKey: true, onCancel: { closePermissionPanel() })
        panel.center()
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        permissionPanel = panel
    }

    private static func closePermissionPanel() {
        permissionPanel?.orderOut(nil)
        permissionPanel = nil
    }

    // MARK: - Helpers

    private static func floatingPanel(content: some View, canBecomeKey: Bool = false, onCancel: (() -> Void)? = nil) -> NSPanel {
        floatingPanel(view: NSHostingView(rootView: content.somewherePanel()), canBecomeKey: canBecomeKey, onCancel: onCancel)
    }

    /// `view` draws the panel's own background, with `somewherePanel()`.
    static func floatingPanel(view: NSView, canBecomeKey: Bool = false, onCancel: (() -> Void)? = nil) -> NSPanel {
        view.layoutSubtreeIfNeeded()
        let panel = FloatingPanel(
            contentRect: CGRect(origin: .zero, size: view.fittingSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.allowsKey = canBecomeKey
        panel.onCancel = onCancel
        panel.contentView = view
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.invalidateShadow()
        return panel
    }
}

extension View {
    /// The ground of a floating panel, in the user's theme.
    @MainActor
    func somewherePanel() -> some View {
        environment(\.somewhereTheme, ThemeStore.shared.theme)
            .background(SomewhereColor.bg)
            .clipShape(RoundedRectangle(cornerRadius: SomewhereRadius.md, style: .continuous))
    }
}

private final class FloatingPanel: NSPanel {
    var allowsKey = false
    var onCancel: (() -> Void)?
    override var canBecomeKey: Bool { allowsKey }

    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }
}

/// Where something was saved, as the confirmation names it.
enum SavedPlace: Equatable, Sendable {
    case inbox
    case space(String)
}

private struct PermissionOffView: View {
    let message: String
    let openSettings: () -> Void
    let dismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: SomewhereSpacing.s5) {
            Text(message)
                .somewhereText(.title)
                .foregroundStyle(SomewhereColor.text)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: SomewhereSpacing.s2) {
                Spacer()
                Button("Not now", action: dismiss)
                    .buttonStyle(.somewhere())
                    .keyboardShortcut(.cancelAction)
                Button("Open System Settings", action: openSettings)
                    .buttonStyle(.somewhere(.primary))
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(SomewhereSpacing.s5)
        .frame(width: SomewhereContainer.sm)
    }
}
