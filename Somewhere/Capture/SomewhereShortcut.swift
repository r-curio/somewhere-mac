import AppKit
import KeyboardShortcuts

/// The global shortcuts Somewhere registers, with their default key combinations.
///
/// Most defaults use Control-Option-Command plus a letter. That chord is rarely
/// used by apps (they favour Command, Shift-Command and Option-Command), macOS
/// reserves only a handful of non-letter combinations with it, and window
/// managers such as Rectangle and Magnet stick to Control-Option or arrow keys.
/// The screenshot is Option-Command-4, next to macOS's own Shift-Command-4. macOS leaves it
/// free, but it does hide an app's own Option-Command-4, such as Heading 4 in Google Docs.
/// Users can change or clear each one in Settings.
enum SomewhereShortcut: String, CaseIterable, Sendable {
    case capturePanel
    case screenshot
    case savePage
    case saveQuote

    /// The KeyboardShortcuts name, which is also the key the user's choice is stored under.
    var name: KeyboardShortcuts.Name {
        switch self {
        case .capturePanel: .capturePanel
        case .screenshot: .screenshot
        case .savePage: .savePage
        case .saveQuote: .saveQuote
        }
    }

    /// The combination used until the user changes or clears it.
    var defaultShortcut: KeyboardShortcuts.Shortcut {
        let modifiers: NSEvent.ModifierFlags = [.control, .option, .command]
        return switch self {
        case .capturePanel: .init(.k, modifiers: modifiers)
        case .screenshot: .init(.four, modifiers: [.option, .command])
        case .savePage: .init(.l, modifiers: modifiers)
        case .saveQuote: .init(.t, modifiers: modifiers)
        }
    }

    /// What pressing the shortcut does.
    var action: AppAction {
        switch self {
        case .capturePanel: .showCapturePanel
        case .screenshot: .takeScreenshot
        case .savePage: .savePage
        case .saveQuote: .saveQuote
        }
    }
}

extension SomewhereShortcut {
    private static let movedKey = "MovedScreenshotDefault"
    private static let oldScreenshotDefault = KeyboardShortcuts.Shortcut(.s, modifiers: [.control, .option, .command])

    /// Where KeyboardShortcuts keeps the choice: JSON, or `false` once cleared.
    var storageKey: String { "KeyboardShortcuts_\(rawValue)" }

    /// Moves a Mac that still has the first screenshot default, ⌃⌥⌘S, to ⌥⌘4. KeyboardShortcuts
    /// stores a default the first time Somewhere runs, so a new one in the code doesn't reach it.
    /// Runs once: anyone who picks ⌃⌥⌘S after that keeps it.
    static func moveScreenshotDefault(in defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: movedKey) else { return }
        defaults.set(true, forKey: movedKey)
        let new = screenshot.defaultShortcut
        guard
            screenshot.stored(in: defaults) == oldScreenshotDefault,
            // Two actions on one shortcut would both run.
            !allCases.contains(where: { $0.stored(in: defaults) == new }),
            let data = try? JSONEncoder().encode(new)
        else { return }
        defaults.set(String(decoding: data, as: UTF8.self), forKey: screenshot.storageKey)
    }

    private func stored(in defaults: UserDefaults) -> KeyboardShortcuts.Shortcut? {
        guard let json = defaults.string(forKey: storageKey) else { return nil }
        return try? JSONDecoder().decode(KeyboardShortcuts.Shortcut.self, from: Data(json.utf8))
    }
}

extension KeyboardShortcuts.Name {
    static let capturePanel = Self(SomewhereShortcut.capturePanel.rawValue, initial: SomewhereShortcut.capturePanel.defaultShortcut)
    static let screenshot = Self(SomewhereShortcut.screenshot.rawValue, initial: SomewhereShortcut.screenshot.defaultShortcut)
    static let savePage = Self(SomewhereShortcut.savePage.rawValue, initial: SomewhereShortcut.savePage.defaultShortcut)
    static let saveQuote = Self(SomewhereShortcut.saveQuote.rawValue, initial: SomewhereShortcut.saveQuote.defaultShortcut)
}
