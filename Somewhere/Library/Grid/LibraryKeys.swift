import AppKit

/// A key the library window acts on.
enum LibraryKey: Equatable {
    case left, right, up, down
    case enter, escape, delete, space
    case character(Character)

    /// `nil` for anything with Control or Option, which Somewhere leaves alone.
    init?(_ event: NSEvent) {
        let modifiers = event.modifierFlags.intersection([.control, .option])
        guard modifiers.isEmpty, let character = event.charactersIgnoringModifiers?.lowercased().first else { return nil }
        switch event.specialKey {
        case .leftArrow: self = .left
        case .rightArrow: self = .right
        case .upArrow: self = .up
        case .downArrow: self = .down
        case .carriageReturn, .enter: self = .enter
        case .delete, .deleteForward: self = .delete
        case nil where character == "\u{1B}": self = .escape
        case nil where character == " ": self = .space
        case nil: self = .character(character)
        default: return nil
        }
    }
}

/// Sends key presses in the library window to the model while nothing is being typed.
///
/// A monitor rather than SwiftUI's `onKeyPress`, which only hears keys while one of its own
/// views has focus. The arrow keys have to work as soon as the window opens.
@MainActor
final class LibraryKeyMonitor {
    private var monitor: Any?

    init(window: NSWindow, handle: @escaping @MainActor (LibraryKey, NSEvent.ModifierFlags) -> Bool) {
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak window] event in
            // Local monitors run on the main thread.
            let handled = MainActor.assumeIsolated {
                guard
                    let window, event.window === window, window.attachedSheet == nil,
                    !(window.firstResponder is NSText), let key = LibraryKey(event)
                else { return false }
                // Holding Esc steps back once, not all the way out.
                if key == .escape, event.isARepeat { return true }
                return handle(key, event.modifierFlags)
            }
            return handled ? nil : event
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}
