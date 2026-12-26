import AppKit
import ApplicationServices
import Carbon.HIToolbox

/// Reads the words selected in the app in front. Needs the Accessibility permission.
///
/// Most Mac apps give them up when asked. Browsers, PDFs and books often don't, so for those Somewhere
/// presses ⌘C and puts back what was on the clipboard.
@MainActor
struct SelectionReader {
    /// How long an app gets to answer, or to copy.
    nonisolated private static let timeout: Duration = .seconds(1)

    /// `nil` when nothing is selected.
    func selectedText(in app: NSRunningApplication) async -> String? {
        let processID = app.processIdentifier
        // Off the main thread, since an app that is busy keeps the caller waiting.
        let answer = await Task.detached(priority: .userInitiated) { Self.ask(processID) }.value
        switch answer {
        case .text(let text): return text
        case .password: return nil
        case .unknown: return await copy(from: app)
        }
    }

    // MARK: - Asking

    private enum Answer: Sendable {
        case text(String)
        /// Never copied, whatever the app would allow.
        case password
        /// Nothing is selected, or the app doesn't say.
        case unknown
    }

    nonisolated private static func ask(_ processID: pid_t) -> Answer {
        let app = AXUIElementCreateApplication(processID)
        AXUIElementSetMessagingTimeout(app, Float(timeout.components.seconds))
        guard let focused = attribute(kAXFocusedUIElementAttribute, of: app), CFGetTypeID(focused) == AXUIElementGetTypeID() else {
            return .unknown
        }
        let element = unsafeDowncast(focused, to: AXUIElement.self)
        if attribute(kAXSubroleAttribute, of: element) as? String == kAXSecureTextFieldSubrole { return .password }
        guard let text = attribute(kAXSelectedTextAttribute, of: element) as? String, !text.isEmpty else { return .unknown }
        return .text(text)
    }

    nonisolated private static func attribute(_ name: String, of element: AXUIElement) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    // MARK: - Copying

    private func copy(from app: NSRunningApplication) async -> String? {
        await keysReleased()
        // The user may have moved on while the app was being asked.
        guard app.isActive, let source = CGEventSource(stateID: .privateState) else { return nil }

        let clipboard = NSPasteboard.general
        let kept = ClipboardCopy(of: clipboard)
        let before = clipboard.changeCount
        for isDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: KeyboardLayout.keyCode(for: "c") ?? CGKeyCode(kVK_ANSI_C), keyDown: isDown)
            event?.flags = .maskCommand
            event?.post(tap: .cgSessionEventTap)
        }
        let didCopy = await wait { clipboard.changeCount != before }
        guard didCopy else { return nil }
        // Some apps clear the clipboard first and write to it a moment later.
        _ = await wait(atMost: .milliseconds(200)) { clipboard.string(forType: .string) != nil }
        let text = clipboard.string(forType: .string)
        kept.restore(to: clipboard)
        return text
    }

    /// The shortcut's own keys may still be down, and would turn ⌘C into something else.
    private func keysReleased() async {
        _ = await wait {
            CGEventSource.flagsState(.combinedSessionState)
                .intersection([.maskControl, .maskAlternate, .maskShift, .maskCommand]).isEmpty
        }
    }

    private func wait(atMost limit: Duration = timeout, until isDone: () -> Bool) async -> Bool {
        let end = ContinuousClock.now + limit
        while !isDone() {
            guard ContinuousClock.now < end else { return false }
            try? await Task.sleep(for: .milliseconds(15))
        }
        return true
    }
}

/// Everything on a pasteboard, to be put back later.
struct ClipboardCopy {
    private let items: [[(type: NSPasteboard.PasteboardType, data: Data)]]

    init(of pasteboard: NSPasteboard) {
        items = (pasteboard.pasteboardItems ?? []).map { item in
            item.types.compactMap { type in item.data(forType: type).map { (type, $0) } }
        }
    }

    func restore(to pasteboard: NSPasteboard) {
        pasteboard.clearContents()
        pasteboard.writeObjects(items.map { contents in
            let item = NSPasteboardItem()
            for (type, data) in contents { item.setData(data, forType: type) }
            return item
        })
    }
}

/// Finds keys by what they type, since C isn't in the same place on every keyboard.
enum KeyboardLayout {
    @MainActor
    static func keyCode(for character: Character) -> CGKeyCode? {
        guard
            let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
            let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data
        return data.withUnsafeBytes { bytes in
            guard let layout = bytes.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else { return nil }
            // With ⌘ down, because some layouts change with it, such as Dvorak with QWERTY for shortcuts.
            let command = UInt32(cmdKey >> 8) & 0xFF
            return (CGKeyCode(0)..<128).first { code in
                var deadKeys: UInt32 = 0
                var length = 0
                var typed = [UniChar](repeating: 0, count: 4)
                let status = UCKeyTranslate(
                    layout, code, UInt16(kUCKeyActionDown), command, UInt32(LMGetKbdType()),
                    OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeys, typed.count, &length, &typed
                )
                return status == noErr && String(utf16CodeUnits: typed, count: length) == String(character)
            }
        }
    }
}
