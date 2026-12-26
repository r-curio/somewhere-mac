import AppKit
import ApplicationServices
import Carbon.HIToolbox

/// What an app in front has selected.
enum Selection: Equatable, Sendable {
    case text(String)
    case nothing
    /// The app hangs, or copying from it would lose what is on the clipboard.
    case unreadable
}

/// Reads the words selected in the app in front. Needs the Accessibility permission.
///
/// Most Mac apps give them up when asked. Browsers, PDFs and books often don't, so for those Somewhere
/// presses ⌘C and puts back what was on the clipboard.
@MainActor
struct SelectionReader {
    /// How long an app gets to answer each question, in seconds.
    var answerTimeout: Float = 1
    /// How long it gets to copy. A long selection in a PDF takes a while.
    var copyTimeout: Duration = .seconds(2)
    /// How long reading what is on the clipboard may take. It can be large, or on another device.
    var clipboardTimeout: Duration = .seconds(10)

    /// For when something else happens if nothing is selected, and the user is waiting for it.
    static let quick = SelectionReader(answerTimeout: 0.5, copyTimeout: .milliseconds(700), clipboardTimeout: .seconds(1))

    func selection(in app: NSRunningApplication) async -> Selection {
        let processID = app.processIdentifier
        let timeout = answerTimeout
        // Off the main thread, since an app that is busy keeps the caller waiting.
        let answer = await Task.detached(priority: .userInitiated) { Self.ask(processID, timeout: timeout) }.value
        switch answer {
        case .known(let selection): return selection
        case .unknown: return await copy(from: app)
        }
    }

    // MARK: - Asking

    private enum Answer: Sendable {
        case known(Selection)
        /// The app doesn't say, so it has to copy.
        case unknown
    }

    nonisolated private static func ask(_ processID: pid_t, timeout: Float) -> Answer {
        // Set on this, the limit counts for every element.
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), timeout)
        let app = AXUIElementCreateApplication(processID)
        guard let focused = attribute(kAXFocusedUIElementAttribute, of: app).value, CFGetTypeID(focused) == AXUIElementGetTypeID() else {
            return canCopy(app) ? .unknown : .known(.nothing)
        }
        let element = unsafeDowncast(focused, to: AXUIElement.self)
        let subrole = attribute(kAXSubroleAttribute, of: element)
        // A password is never copied, whatever the app would allow. Nor is anything that could be one.
        if subrole.value as? String == kAXSecureTextFieldSubrole { return .known(.nothing) }
        if subrole.error == .cannotComplete { return .known(.unreadable) }

        let selected = attribute(kAXSelectedTextAttribute, of: element)
        if let text = selected.value as? String, !text.isEmpty { return .known(.text(text)) }
        // Pressing ⌘C now would make some apps copy the whole line, or Preview the whole page. "No value"
        // is how an app says that it knows about selected text and there is none.
        if !isWebContent(element), selected.error == .noValue || hasOnlyACursor(element) { return .known(.nothing) }
        return canCopy(app) ? .unknown : .known(.nothing)
    }

    /// Whether Copy in the app's menus is on. Pressing ⌘C while it is off only makes the Mac beep.
    /// True as well when there is no such item, or the app doesn't say, or takes too long to.
    nonisolated private static func canCopy(_ app: AXUIElement) -> Bool {
        func children(of element: AXUIElement) -> [AXUIElement] {
            attribute(kAXChildrenAttribute, of: element).value as? [AXUIElement] ?? []
        }
        guard let bar = attribute(kAXMenuBarAttribute, of: app).value, CFGetTypeID(bar) == AXUIElementGetTypeID() else { return true }
        let end = ContinuousClock.now + .milliseconds(300)
        for item in children(of: unsafeDowncast(bar, to: AXUIElement.self)).lazy.flatMap(children).flatMap(children) {
            // Found by its keys, since its name depends on the language.
            let key = attribute(kAXMenuItemCmdCharAttribute, of: item)
            guard key.error != .cannotComplete, ContinuousClock.now < end else { return true }
            guard key.value as? String == "C", attribute(kAXMenuItemCmdModifiersAttribute, of: item).value as? Int == 0 else { continue }
            return attribute(kAXEnabledAttribute, of: item).value as? Bool ?? true
        }
        return true
    }

    /// Web pages, and apps built like them, say that nothing is selected even when something is.
    nonisolated private static func isWebContent(_ element: AXUIElement) -> Bool {
        var names: CFArray?
        guard AXUIElementCopyAttributeNames(element, &names) == .success, let names = names as? [String] else { return true }
        return names.contains("AXDOMIdentifier")
    }

    /// Whether the keyboard is in text with nothing selected.
    nonisolated private static func hasOnlyACursor(_ element: AXUIElement) -> Bool {
        guard let range = attribute(kAXSelectedTextRangeAttribute, of: element).value, CFGetTypeID(range) == AXValueGetTypeID() else {
            return false
        }
        var selected = CFRange()
        return AXValueGetValue(unsafeDowncast(range, to: AXValue.self), .cfRange, &selected) && selected.length == 0
    }

    nonisolated private static func attribute(_ name: String, of element: AXUIElement) -> (value: CFTypeRef?, error: AXError) {
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(element, name as CFString, &value)
        return (error == .success ? value : nil, error)
    }

    // MARK: - Copying

    private func copy(from app: NSRunningApplication) async -> Selection {
        await keysReleased()
        // Off the main thread too: another app may have to make its part of the clipboard first.
        let reading = Reading()
        Task { reading.finish(with: await Task.detached(priority: .userInitiated) { ClipboardCopy(of: .general) }.value) }
        _ = await wait(atMost: clipboardTimeout) { reading.isDone }
        guard let kept = reading.copy else { return .unreadable }
        // The user may have moved on, or copied something, while Somewhere was reading.
        let clipboard = NSPasteboard.general
        guard clipboard.changeCount == kept.changeCount,
              NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier,
              let source = CGEventSource(stateID: .privateState) else { return .unreadable }

        for isDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: KeyboardLayout.keyCode(for: "c") ?? CGKeyCode(kVK_ANSI_C), keyDown: isDown)
            event?.flags = .maskCommand
            event?.post(tap: .cgSessionEventTap)
        }
        guard await wait(atMost: copyTimeout, until: { clipboard.changeCount != kept.changeCount }) else {
            restoreLateCopy(over: kept)
            return .nothing
        }
        // Some apps clear the clipboard first and write to it a moment later.
        _ = await wait(atMost: .milliseconds(200)) { clipboard.string(forType: .string) != nil }
        let text = Self.selectedText(copiedTo: clipboard)
        kept.restore(to: clipboard)
        return text.map(Selection.text) ?? .nothing
    }

    private final class Reading {
        private(set) var copy: ClipboardCopy?
        private(set) var isDone = false

        func finish(with copy: ClipboardCopy?) {
            self.copy = copy
            isDone = true
        }
    }

    /// Puts the clipboard back when the app copies after all, some time after Somewhere stopped waiting.
    /// Left alone once the user has clicked or pressed ⌘, since then it may be something they copied.
    private func restoreLateCopy(over kept: ClipboardCopy) {
        func userActions() -> [UInt32] {
            [.flagsChanged, .leftMouseDown, .rightMouseDown].map { CGEventSource.counterForEventType(.hidSystemState, eventType: $0) }
        }
        let before = userActions()
        Task {
            let clipboard = NSPasteboard.general
            guard await wait(atMost: .seconds(4), until: { clipboard.changeCount != kept.changeCount || userActions() != before }),
                  userActions() == before else { return }
            _ = await wait(atMost: .milliseconds(200)) { clipboard.string(forType: .string) != nil }
            kept.restore(to: clipboard)
        }
    }

    /// `nil` when what was copied isn't words the user selected: a file in Finder, which brings its name
    /// along, or the whole line that code editors copy when nothing is selected.
    static func selectedText(copiedTo pasteboard: NSPasteboard) -> String? {
        guard pasteboard.availableType(from: [.fileURL]) == nil else { return nil }
        if let editorData = pasteboard.data(forType: .init("org.chromium.web-custom-data")),
           editorData.range(of: Data("\"isFromEmptySelection\":true".utf16.flatMap { [UInt8($0 & 0xFF), UInt8($0 >> 8)] })) != nil {
            return nil
        }
        return pasteboard.string(forType: .string)
    }

    /// The shortcut's own keys may still be down, and would turn ⌘C into something else.
    /// Only the keyboard's own state counts: the other one still has the ⌘ of the last ⌘C from here.
    private func keysReleased() async {
        _ = await wait(atMost: .seconds(1)) {
            CGEventSource.flagsState(.hidSystemState)
                .intersection([.maskControl, .maskAlternate, .maskShift, .maskCommand]).isEmpty
        }
    }

    private func wait(atMost limit: Duration, until isDone: () -> Bool) async -> Bool {
        let end = ContinuousClock.now + limit
        while !isDone() {
            guard ContinuousClock.now < end else { return false }
            try? await Task.sleep(for: .milliseconds(15))
        }
        return true
    }
}

/// Everything on a pasteboard, to be put back later.
struct ClipboardCopy: Sendable {
    let changeCount: Int
    private let items: [[(type: NSPasteboard.PasteboardType, data: Data)]]

    /// `nil` when part of it can't be read, and so couldn't be put back: the app that promised it is
    /// stuck, it's on another device, or macOS doesn't allow it.
    init?(of pasteboard: NSPasteboard) {
        changeCount = pasteboard.changeCount
        var items: [[(type: NSPasteboard.PasteboardType, data: Data)]] = []
        for item in pasteboard.pasteboardItems ?? [] {
            let contents = item.types.compactMap { type in item.data(forType: type).map { (type, $0) } }
            guard !contents.isEmpty || item.types.isEmpty else { return nil }
            items.append(contents)
        }
        self.items = items
        if items.isEmpty, pasteboard.types?.isEmpty == false { return nil }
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
