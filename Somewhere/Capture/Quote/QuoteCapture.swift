import AppKit
import ApplicationServices

/// Saves the words selected in any app as a quote (#10), from its shortcut or the Services menu.
///
/// The Services menu hands the words over, so it needs no permission. The shortcut has to fetch them,
/// which macOS allows once Somewhere is turned on in Accessibility.
@MainActor
final class QuoteCapture: NSObject {
    static let shared = QuoteCapture()

    /// Whether macOS has passed on words from the Services menu since Somewhere opened.
    private(set) var hasServedRequest = false
    private var isSaving = false
    /// The app the user was in before Somewhere came to the front.
    private var previousApp: NSRunningApplication?
    private var cameToFront: ContinuousClock.Instant?

    /// Call as early as possible: when the Services menu opens Somewhere, the app it was used in is
    /// still in front for a moment.
    static func register() {
        AppActions.shared.setHandler(for: .saveQuote) { shared.saveSelection() }
        shared.followFrontApp()
    }

    /// Puts "Save Quote to Somewhere" to work. `NSServices` in Info.plist adds it to the menu.
    /// Call when the app finishes launching: a request can come at once.
    func installService() {
        NSApp.servicesProvider = self
        // Otherwise the item can wait for the next login to appear.
        NSUpdateDynamicServices()
    }

    // MARK: - The shortcut

    func saveSelection() {
        // Read before anything appears, so it is the app the user was looking at.
        guard !isSaving, let app = NSWorkspace.shared.frontmostApplication else { return }
        guard app.processIdentifier != ProcessInfo.processInfo.processIdentifier else {
            show(.noText)
            return
        }
        switch AccessibilityPermission.nextStep() {
        case .capture: break
        case .askSystem:
            AccessibilityPermission.request()
            return
        case .explainFix:
            CapturePanels.showAccessibilityOff()
            return
        }
        isSaving = true
        Task {
            defer { isSaving = false }
            switch await SelectionReader().selection(in: app) {
            case .text(let text): await save(text, from: app)
            case .nothing: show(.noText)
            case .unreadable: show(.failed)
            }
        }
    }

    // MARK: - The Services menu

    /// Named by `NSMessage` in Info.plist. The words are on `pasteboard`, which isn't the clipboard.
    @objc func saveQuote(_ pasteboard: NSPasteboard, userData: String, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        hasServedRequest = true
        let text = pasteboard.string(forType: .string)
        let app = appUsingServices()
        Task {
            if let app { await handBack(to: app) }
            guard let text else {
                show(.noText)
                return
            }
            await save(text, from: app)
        }
    }

    /// The app whose Services menu was used, or `nil` when it was Somewhere's own. macOS doesn't say, and
    /// brings Somewhere to the front just before or just after it passes on the words.
    private func appUsingServices() -> NSRunningApplication? {
        let front = NSWorkspace.shared.frontmostApplication
        guard front == .current else { return front }
        let wasInFront = NSApp.isActive && cameToFront.map { ContinuousClock.now - $0 > .seconds(1) } ?? false
        return wasInFront ? nil : previousApp
    }

    /// Lets the user carry on in `app`, so that saving doesn't put the library over what they are reading.
    private func handBack(to app: NSRunningApplication) async {
        let end = ContinuousClock.now + .seconds(1)
        while !NSApp.isActive, ContinuousClock.now < end { try? await Task.sleep(for: .milliseconds(10)) }
        guard NSApp.isActive else { return }
        NSApp.yieldActivation(to: app)
        app.activate(from: .current)
    }

    private func followFrontApp() {
        let front = NSWorkspace.shared.frontmostApplication
        previousApp = front == .current ? nil : front
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(appCameToFront), name: NSWorkspace.didActivateApplicationNotification, object: nil
        )
    }

    @objc private func appCameToFront(_ notification: Notification) {
        guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
        if app == .current {
            cameToFront = .now
        } else {
            previousApp = app
        }
    }

    // MARK: - Saving

    func save(_ text: String, from app: NSRunningApplication?) async {
        guard let store = try? LibraryStore(rootURL: LibraryStore.currentRootURL()) else {
            show(.failed)
            return
        }
        let source = app.map { FrontmostApp(name: $0.localizedName, bundleID: $0.bundleIdentifier) }
        show(await QuoteSaver().save(text, from: source, processID: app?.processIdentifier, in: store))
    }

    private func show(_ result: QuoteSaveResult) {
        if case .saved = result {
            CapturePanels.showSaved(thumbnail: nil)
        } else {
            // Wisp keeps still, since nothing new was saved.
            SaveNotifier.shared.post(result.note)
        }
    }
}

/// The Accessibility permission, asked for the first time a quote is saved with the shortcut.
enum AccessibilityPermission {
    private static let askedKey = "accessibilityAsked"

    /// System Settings › Privacy & Security › Accessibility, or Device Control and Data Access from macOS 27.
    static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!

    /// What System Settings calls it. macOS 27 renamed the page, and still has one called Accessibility,
    /// which is something else.
    static var pageName: String {
        if #available(macOS 27, *) {
            String(localized: "Device Control and Data Access")
        } else {
            String(localized: "Accessibility")
        }
    }

    static var isOn: Bool { AXIsProcessTrusted() }

    static func nextStep(defaults: UserDefaults = .standard) -> PermissionStep {
        PermissionStep.next(hasAccess: isOn, hasAskedBefore: defaults.bool(forKey: askedKey))
    }

    /// Shows the macOS prompt, which offers to open System Settings, and adds Somewhere to the list there.
    static func request(defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: askedKey)
        // The value of `kAXTrustedCheckOptionPrompt`, a global that Swift 6 doesn't let through.
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    static func openSystemSettings() {
        // Puts Somewhere back in the list if it was reset, so there is a switch to turn on.
        request()
        NSWorkspace.shared.open(settingsURL)
    }
}
