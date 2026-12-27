import AppKit
import KeyboardShortcuts
import Observation

/// Listens for a new shortcut while one is being changed in Settings.
///
/// KeyboardShortcuts has its own recorder, but it is a macOS search field and can't be drawn as
/// key caps. This one follows the same rules: Esc keeps the old shortcut, Delete clears it, and
/// Somewhere's shortcuts are off meanwhile, so pressing one records it instead of running it.
@MainActor
@Observable
final class ShortcutRecorder {
    private(set) var recording: SomewhereShortcut?
    var isRecording: Bool { recording != nil }
    /// Goes up with each shortcut saved or cleared, so the rows read theirs again.
    private(set) var changes = 0
    /// Goes up with each key press that can't be a shortcut.
    private(set) var refusals = 0

    @ObservationIgnored private var monitor: Any?
    /// Tells one recording from the next.
    @ObservationIgnored private var session = 0
    @ObservationIgnored private var resignObserver: NSObjectProtocol?

    /// What a key press means while recording.
    enum Answer: Equatable {
        case record(KeyboardShortcuts.Shortcut)
        case clear
        case cancel
        /// Leaves recording, and the key goes on to macOS.
        case moveOn
        /// Not a shortcut, such as a letter on its own.
        case refuse
    }

    func start(_ shortcut: SomewhereShortcut, in window: NSWindow?) {
        stop()
        recording = shortcut
        session += 1
        KeyboardShortcuts.isEnabled = false
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseUp]) { [weak self] event in
            // Local monitors run on the main thread.
            MainActor.assumeIsolated {
                guard let self else { return false }
                if event.type == .keyDown { return self.take(event) }
                self.stopAfterClick()
                return false
            } ? nil : event
        }
        resignObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification, object: window, queue: nil
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.stop() }
        }
    }

    /// Keeps whatever shortcut is set. Always called before the window goes, or Somewhere's global
    /// shortcuts would stay off.
    func stop() {
        guard isRecording else { return }
        recording = nil
        if let monitor { NSEvent.removeMonitor(monitor) }
        if let resignObserver { NotificationCenter.default.removeObserver(resignObserver) }
        monitor = nil
        resignObserver = nil
        KeyboardShortcuts.isEnabled = true
    }

    /// A click ends recording once it has landed, so it can still be on Clear or on another shortcut.
    private func stopAfterClick() {
        let session = session
        Task { if self.session == session { stop() } }
    }

    func clear() {
        guard let recording else { return }
        stop()
        set(nil, for: recording)
    }

    func set(_ shortcut: KeyboardShortcuts.Shortcut?, for action: SomewhereShortcut) {
        KeyboardShortcuts.setShortcut(shortcut, for: action.name)
        changes += 1
    }

    static func answer(to event: NSEvent) -> Answer {
        let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
        if modifiers.isEmpty {
            switch event.specialKey {
            case .tab: return .moveOn
            case .delete, .deleteForward, .backspace: return .clear
            default: if event.charactersIgnoringModifiers == "\u{1B}" { return .cancel }
            }
        }
        // Shift alone isn't enough for macOS to register a global shortcut.
        let isFunctionKey = KeyboardShortcuts.Shortcut(event: event)?.key.map(functionKeys.contains) ?? false
        guard !modifiers.subtracting(.shift).isEmpty || isFunctionKey, let shortcut = KeyboardShortcuts.Shortcut(event: event) else {
            return .refuse
        }
        return .record(shortcut)
    }

    private static let functionKeys: Set<KeyboardShortcuts.Key> = [
        .f1, .f2, .f3, .f4, .f5, .f6, .f7, .f8, .f9, .f10, .f11, .f12, .f13, .f14, .f15, .f16, .f17, .f18, .f19, .f20,
    ]

    /// The other Somewhere shortcut already using these keys.
    static func owner(of shortcut: KeyboardShortcuts.Shortcut, except current: SomewhereShortcut) -> SomewhereShortcut? {
        SomewhereShortcut.allCases.first { $0 != current && KeyboardShortcuts.getShortcut(for: $0.name) == shortcut }
    }

    /// The item in Somewhere's menus, such as Paste, with these keys.
    static func menuItem(using shortcut: KeyboardShortcuts.Shortcut, in menu: NSMenu?) -> NSMenuItem? {
        let key = shortcut.keys.last?.lowercased()
        for item in menu?.items ?? [] {
            if let found = menuItem(using: shortcut, in: item.submenu) { return found }
            var modifiers = item.keyEquivalentModifierMask
            // A capital letter is how menus write Shift.
            if item.keyEquivalent != item.keyEquivalent.lowercased() { modifiers.insert(.shift) }
            if !item.keyEquivalent.isEmpty, item.keyEquivalent.lowercased() == key, modifiers == shortcut.modifiers { return item }
        }
        return nil
    }

    /// True when the key press was used up.
    private func take(_ event: NSEvent) -> Bool {
        guard let recording else { return false }
        switch Self.answer(to: event) {
        case .cancel: stop()
        case .clear: clear()
        case .refuse:
            NSSound.beep()
            refusals += 1
        case .moveOn:
            stop()
            return false
        case .record(let shortcut):
            let window = event.window
            stop()
            // A turn later, so the key press is over before an alert opens.
            Task { await save(shortcut, for: recording, in: window) }
        }
        return true
    }

    private func save(_ shortcut: KeyboardShortcuts.Shortcut, for action: SomewhereShortcut, in window: NSWindow?) async {
        if let owner = Self.owner(of: shortcut, except: action) {
            _ = await Self.ask(String(localized: "“\(owner.setting.title)” already uses \(shortcut.description)"), buttons: [String(localized: "OK")], in: window)
            return
        }
        // As a global shortcut it would take Paste or Quit away from every app.
        if let item = Self.menuItem(using: shortcut, in: NSApp.mainMenu) {
            _ = await Self.ask(String(localized: "“\(item.title)” already uses \(shortcut.description)"), buttons: [String(localized: "OK")], in: window)
            return
        }
        if shortcut.isTakenBySystem {
            let message = String(localized: "macOS already uses \(shortcut.description)")
            guard await Self.ask(message, buttons: [String(localized: "Cancel"), String(localized: "Use Anyway")], in: window) == .alertSecondButtonReturn else { return }
        }
        set(shortcut, for: action)
    }

    private static func ask(_ message: String, buttons: [String], in window: NSWindow?) async -> NSApplication.ModalResponse {
        let alert = NSAlert()
        alert.messageText = message
        for button in buttons { alert.addButton(withTitle: button) }
        guard let window else { return alert.runModal() }
        return await alert.beginSheetModal(for: window)
    }
}

extension KeyboardShortcuts.Shortcut {
    /// Each key on its own, such as "⌥", "⌘" and "4".
    @MainActor var keys: [String] {
        let text = description
        let modifiers = text.prefix { "⌃⌥⇧⌘".contains($0) }
        return modifiers.map(String.init) + [String(text.dropFirst(modifiers.count))]
    }
}
