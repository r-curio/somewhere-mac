import AppKit
import Observation
import SwiftUI

/// The capture panel (#7): a small sheet over whatever app is in front, for typing a note or pasting
/// and dropping something to keep. Everything goes to Unsorted.
///
/// Words land in the field, to be read over before Return saves them. Pictures, files and dropped
/// links have nothing to edit, so they are saved at once, along with any words typed first.
@MainActor
final class CapturePanel {
    static let shared = CapturePanel()

    private let target: DropImporter.Target
    private(set) var panel: NSPanel?
    private(set) var draft: CaptureDraft?
    /// Notes that couldn't be saved while another was being written. Each opens again in turn.
    private var unsaved: [CaptureDraft] = []

    init(target: DropImporter.Target = .inbox) {
        self.target = target
    }

    /// Plugs the panel into the menu item, the library's New button and the global shortcut.
    static func register() {
        AppActions.shared.setHandler(for: .showCapturePanel) { shared.show() }
    }

    func show() {
        if let panel, let draft, draft.canSave || panel.isKeyWindow {
            // Pressed again: back to the note in progress, on the screen in use now.
            if let screen = NSScreen.main, screen != panel.screen {
                panel.setFrameOrigin(Self.origin(for: panel.frame.size, on: screen.visibleFrame))
            }
            panel.makeKeyAndOrderFront(nil)
            return
        }
        // An empty panel left open somewhere starts again, from the app in front now.
        // Read before anything appears, so the source is the app the user was looking at.
        let frontmost = NSWorkspace.shared.frontmostApplication.map {
            FrontmostApp(name: $0.localizedName, bundleID: $0.bundleIdentifier)
        }
        open(CaptureDraft(source: frontmost?.bundleID == Bundle.main.bundleIdentifier ? nil : frontmost))
    }

    func open(_ draft: CaptureDraft) {
        close()
        let editor = CaptureEditor(draft: draft)
        editor.textView.onSave = { [weak self] in self?.save() }
        editor.textView.onCancel = { [weak self] in self?.dismiss() }
        editor.textView.onPaste = { [weak self] in
            if self?.take($0, isDrop: false) == true { return true }
            draft.refusals += 1
            return false
        }

        let content = CaptureDropView(rootView: CapturePanelView(
            draft: draft, editor: editor,
            save: { [weak self] in self?.save() },
            cancel: { [weak self] in self?.dismiss() }
        ).somewherePanel())
        content.onDrop = { [weak self] in self?.take($0, isDrop: true) ?? false }
        content.onTarget = { draft.isDropTarget = $0 }

        let panel = CapturePanels.floatingPanel(view: content, canBecomeKey: true) { [weak self] in self?.dismiss() }
        self.draft = draft
        self.panel = panel
        draft.onResize = { [weak self] in self?.fitContent() }
        if let screen = NSScreen.main { panel.setFrameOrigin(Self.origin(for: panel.frame.size, on: screen.visibleFrame)) }
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(editor.textView)
    }

    func close() {
        panel?.orderOut(nil)
        panel = nil
        draft = nil
    }

    /// Closes the note in hand, and brings back the next that couldn't be saved.
    private func dismiss() {
        close()
        if !unsaved.isEmpty { open(unsaved.removeFirst()) }
    }

    func save() {
        guard let draft else { return }
        draft.finishComposing()
        guard draft.canSave else { return }
        finish(DropImporter.importText(draft.text, from: draft.source, to: target), draft)
    }

    /// Takes what was pasted or dropped. `false` when there is nothing in it Somewhere can read.
    func take(_ pasteboard: NSPasteboard, isDrop: Bool) -> Bool {
        guard let draft, PasteboardReader.canRead(pasteboard) else { return false }
        if let words = PasteboardReader.words(on: pasteboard, isDrop: isDrop) {
            draft.insert(words)
            // Dragging them out of another app gave that one the keyboard.
            panel?.makeKeyAndOrderFront(nil)
            return true
        }
        draft.finishComposing()
        // A drop comes from the app it was dragged out of. A paste comes from the app that declared
        // itself, else the one on the chip. With the chip taken off, the user doesn't want either.
        let source: FrontmostApp? = if draft.isSourceRemoved {
            nil
        } else if isDrop {
            PasteboardReader.sourceApp(of: pasteboard)
        } else {
            PasteboardReader.declaredSourceApp(of: pasteboard) ?? draft.source
        }
        let saving = DropImporter.importContents(
            of: pasteboard, to: target, acceptsPromises: isDrop, from: source, note: draft.canSave ? draft.text : nil
        )
        finish(saving, draft)
        return true
    }

    /// Closes at once, so the user is back where they were, and returns what was typed if it couldn't be kept.
    private func finish(_ saving: Task<Bool, Never>, _ draft: CaptureDraft) {
        dismiss()
        Task {
            guard await !saving.value, draft.canSave else { return }
            if self.draft?.canSave == true {
                unsaved.append(draft)
            } else {
                open(draft)
            }
        }
    }

    // MARK: - Placement

    /// Centred, a little below the top, where the eye already is and little is covered.
    static func origin(for size: CGSize, on screen: CGRect) -> CGPoint {
        CGPoint(
            x: (screen.midX - size.width / 2).rounded(),
            y: (screen.maxY - screen.height * CaptureMetrics.top - size.height).rounded()
        )
    }

    /// Grows downwards with the note, so the first line stays where it was.
    private func fitContent() {
        guard let panel, let content = panel.contentView else { return }
        content.layoutSubtreeIfNeeded()
        let size = content.fittingSize
        guard size.height != panel.frame.height else { return }
        panel.setFrame(CGRect(x: panel.frame.minX, y: panel.frame.maxY - size.height, width: size.width, height: size.height), display: true)
        panel.invalidateShadow()
    }
}

/// The note being written and the app it was written over.
@MainActor
@Observable
final class CaptureDraft {
    var text: String
    /// The app that was in front. `nil` when that was Somewhere, or once the user takes it off.
    private(set) var source: FrontmostApp?
    private(set) var isSourceRemoved = false
    var editorHeight = CaptureMetrics.minEditorHeight {
        didSet { if editorHeight != oldValue { onResize() } }
    }

    /// Something that can be saved is being dragged over the panel.
    var isDropTarget = false
    /// Goes up with each paste there was nothing to save in.
    var refusals = 0

    @ObservationIgnored var onResize: () -> Void = {}
    /// Puts words where the caret is.
    @ObservationIgnored var insert: (String) -> Void = { _ in }
    /// Keeps words an input method is still working on, such as the last syllable in Korean.
    @ObservationIgnored var finishComposing: () -> Void = {}

    init(text: String = "", source: FrontmostApp? = nil) {
        self.text = text
        self.source = source
    }

    func removeSource() {
        source = nil
        isSourceRemoved = true
    }

    var canSave: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

enum CaptureMetrics {
    static let width = SomewhereSpacing.s9 * 7
    /// How far down the screen the panel starts.
    static let top: CGFloat = 0.12
    private static let padding = SomewhereSpacing.s5 + SomewhereSpacing.s3
    static let minEditorHeight = SomewhereSpacing.s9 * 2 - padding
    /// Longer notes scroll.
    static let maxEditorHeight = SomewhereSpacing.s9 * 5 - padding
}

// MARK: - Views

private struct CapturePanelView: View {
    let draft: CaptureDraft
    let editor: CaptureEditor
    let save: () -> Void
    let cancel: () -> Void

    var body: some View {
        VStack(spacing: .zero) {
            CaptureEditorView(editor: editor)
                .frame(height: draft.editorHeight)
                .padding(.top, SomewhereSpacing.s5)
                .padding(.horizontal, SomewhereSpacing.s5)
                .padding(.bottom, SomewhereSpacing.s3)
            HStack(spacing: SomewhereSpacing.s2) {
                if let source = draft.source, let name = source.name {
                    CaptureSourceChip(name: name, bundleID: source.bundleID) { draft.removeSource() }
                        .transition(.somewhereGrow(from: .leading))
                }
                Spacer(minLength: SomewhereSpacing.s4)
                Button("esc", action: cancel)
                    .buttonStyle(.somewhere(size: .small))
                    .accessibilityLabel("Close")
                Button(action: save) {
                    HStack(spacing: SomewhereSpacing.s2) {
                        Text("Save")
                        Text("↵").opacity(SomewhereOpacity.muted)
                    }
                }
                .buttonStyle(.somewhere(.primary, size: .small))
                // Return saves from the field itself. This is for hands used to ⌘↵ in longer text.
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(!draft.canSave)
                .accessibilityLabel("Save")
            }
            .padding(.top, SomewhereSpacing.s3)
            .padding(.horizontal, SomewhereSpacing.s5)
            .padding(.bottom, SomewhereSpacing.s4)
        }
        .shakes(with: draft.refusals)
        .frame(width: CaptureMetrics.width)
        .overlay { if draft.isDropTarget { DropRing(cornerRadius: SomewhereRadius.md) } }
    }
}

/// Around what a drag would be dropped in.
struct DropRing: View {
    let cornerRadius: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .strokeBorder(SomewhereColor.brand, lineWidth: SomewhereStroke.ring)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .transition(.somewhereFade)
    }
}

/// The app the save came from, which can be taken off.
private struct CaptureSourceChip: View {
    let name: String
    let bundleID: String?
    let remove: () -> Void

    var body: some View {
        HStack(spacing: SomewhereSpacing.s2) {
            if let icon {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: SomewhereSpacing.s4, height: SomewhereSpacing.s4)
                    .accessibilityHidden(true)
            }
            Text(verbatim: name)
                .somewhereText(.sm)
                .foregroundStyle(SomewhereColor.text)
                .lineLimit(1)
            Button(action: remove) {
                SomewhereIcon(.closeLine, size: SomewhereIconSize.small)
                    .foregroundStyle(SomewhereColor.textMuted)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.somewhereIconPress)
            .accessibilityLabel("Remove \(name)")
        }
        .padding(.horizontal, SomewhereSpacing.s2)
        .frame(height: SomewhereControlSize.small.height)
        .background(RoundedRectangle(cornerRadius: SomewhereRadius.sm, style: .continuous).fill(SomewhereColor.surface))
    }

    private var icon: NSImage? {
        bundleID.flatMap(NSWorkspace.shared.urlForApplication(withBundleIdentifier:))
            .map { NSWorkspace.shared.icon(forFile: $0.path) }
    }
}

private struct CaptureEditorView: NSViewRepresentable {
    let editor: CaptureEditor

    func makeNSView(context: Context) -> NSScrollView { editor.scrollView }
    func updateNSView(_ view: NSScrollView, context: Context) {}
}

/// The note field: a text view that reports its words and height to the draft.
@MainActor
private final class CaptureEditor: NSObject, NSTextViewDelegate {
    let scrollView = NSScrollView()
    let textView = CaptureTextView(frame: CGRect(x: 0, y: 0, width: CaptureMetrics.width - SomewhereSpacing.s5 * 2, height: 0))
    private let draft: CaptureDraft

    init(draft: CaptureDraft) {
        self.draft = draft
        super.init()

        let style = SomewhereTextStyle.lg
        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = style.leading
        paragraph.maximumLineHeight = style.leading
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.font = style.nsFont
        textView.textColor = SomewherePalette.text.nsColor
        textView.insertionPointColor = SomewherePalette.brand.nsColor
        textView.defaultParagraphStyle = paragraph
        textView.typingAttributes = [
            .font: style.nsFont, .foregroundColor: SomewherePalette.text.nsColor, .paragraphStyle: paragraph,
            // AppKit puts all the extra space above the words. This centres them in their line.
            .baselineOffset: (style.leading - style.nsFont.somewhereLineHeight) / 2,
        ]
        textView.drawsBackground = false
        textView.textContainerInset = .zero
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainer?.widthTracksTextView = true
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = .width
        textView.maxSize = CGSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        textView.setAccessibilityLabel(String(localized: "Note"))
        textView.delegate = self

        scrollView.documentView = textView
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay

        draft.insert = { [weak self] words in
            guard let textView = self?.textView else { return }
            textView.insertText(words, replacementRange: textView.selectedRange())
        }
        draft.finishComposing = { [weak self] in
            guard let textView = self?.textView, textView.hasMarkedText() else { return }
            textView.unmarkText()
            textView.inputContext?.discardMarkedText()
            self?.update()
        }
        textView.onCompose = { [weak self] in self?.update() }
        if !draft.text.isEmpty { draft.insert(draft.text) }
    }

    func textDidChange(_ notification: Notification) {
        update()
    }

    private func update() {
        draft.text = textView.string
        guard let container = textView.textContainer, let layout = textView.layoutManager else { return }
        layout.ensureLayout(for: container)
        let height = layout.usedRect(for: container).height.rounded(.up)
        draft.editorHeight = min(max(height, CaptureMetrics.minEditorHeight), CaptureMetrics.maxEditorHeight)
    }

    func textView(_ textView: NSTextView, doCommandBy command: Selector) -> Bool {
        guard let textView = textView as? CaptureTextView else { return false }
        switch command {
        // Shift-Return comes as the same command, and starts a new line. So does Option-Return, as its own.
        case #selector(NSResponder.insertNewline(_:)) where NSApp.currentEvent?.modifierFlags.contains(.shift) != true:
            textView.onSave()
            return true
        case #selector(NSResponder.cancelOperation(_:)):
            textView.onCancel()
            return true
        default:
            return false
        }
    }
}

private final class CaptureTextView: NSTextView {
    var onSave: () -> Void = {}
    var onCancel: () -> Void = {}
    var onPaste: (NSPasteboard) -> Bool = { _ in false }
    var onCompose: () -> Void = {}

    /// Words still being composed don't count as a change to the text, but they are in it.
    override func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
        super.setMarkedText(string, selectedRange: selectedRange, replacementRange: replacementRange)
        onCompose()
    }

    /// Drops anywhere on the panel go to `CaptureDropView`, by one set of rules.
    override func updateDragTypeRegistration() {
        unregisterDraggedTypes()
    }

    override func paste(_ sender: Any?) {
        if !onPaste(.general) { NSSound.beep() }
    }

    override func pasteAsPlainText(_ sender: Any?) {
        paste(sender)
    }

    /// A text view turns Paste off when there are no words to paste, but the panel takes pictures and files too.
    override func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        if item.action == #selector(paste(_:)) || item.action == #selector(pasteAsPlainText(_:)) {
            return PasteboardReader.canRead(.general)
        }
        return super.validateUserInterfaceItem(item)
    }
}

/// Holds the panel's content and takes drops anywhere on it.
private final class CaptureDropView: NSView {
    var onDrop: (NSPasteboard) -> Bool = { _ in false }
    /// Told when a drag that can be saved comes over the panel, and when it has gone.
    var onTarget: (Bool) -> Void = { _ in }

    init(rootView: some View) {
        super.init(frame: .zero)
        let hosting = NSHostingView(rootView: rootView)
        hosting.translatesAutoresizingMaskIntoConstraints = false
        addSubview(hosting)
        NSLayoutConstraint.activate([
            hosting.leadingAnchor.constraint(equalTo: leadingAnchor),
            hosting.trailingAnchor.constraint(equalTo: trailingAnchor),
            hosting.topAnchor.constraint(equalTo: topAnchor),
            hosting.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        registerForDraggedTypes(PasteboardReader.acceptedTypes)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        let canRead = PasteboardReader.canRead(sender.draggingPasteboard)
        onTarget(canRead)
        return canRead ? .copy : []
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        PasteboardReader.canRead(sender.draggingPasteboard) ? .copy : []
    }

    override func draggingExited(_ sender: NSDraggingInfo?) { onTarget(false) }
    override func draggingEnded(_ sender: NSDraggingInfo) { onTarget(false) }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        onDrop(sender.draggingPasteboard)
    }
}
