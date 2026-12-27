import AppKit
import KeyboardShortcuts
import SwiftUI

/// A shortcut as key caps. Click it to type a new one, or to clear it.
struct ShortcutControl: View {
    let shortcut: SomewhereShortcut
    let recorder: ShortcutRecorder

    var body: some View {
        // Read again after each change.
        let _ = recorder.changes
        let keys = KeyboardShortcuts.getShortcut(for: shortcut.name)?.keys ?? []
        ZStack(alignment: .trailing) {
            if recorder.recording == shortcut {
                recording(canClear: !keys.isEmpty)
                    // Keys that can't be a shortcut, such as a letter on its own.
                    .shakes(with: recorder.refusals)
                    .transition(.somewhereGrow(from: .trailing))
            } else if keys.isEmpty {
                Button("Add shortcut", action: start)
                    .buttonStyle(.somewhere())
                    .accessibilityLabel("Add shortcut for \(shortcut.setting.title)")
                    .transition(.somewhereGrow(from: .trailing))
            } else {
                Button(action: start) { SomewhereKeyCaps(keys: keys) }
                    .buttonStyle(.somewherePress)
                    .help("Change shortcut")
                    .accessibilityLabel(shortcut.setting.title)
                    .accessibilityValue(keys.joined(separator: " "))
                    .accessibilityAction(named: Text("Clear shortcut")) { recorder.set(nil, for: shortcut) }
                    // Other keys come in as new ones, so a change shows.
                    .id(keys)
                    .transition(.somewhereGrow(from: .trailing))
            }
        }
    }

    private func recording(canClear: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: SomewhereRadius.sm, style: .continuous)
        return HStack(spacing: SomewhereSpacing.s2) {
            Text("Type a shortcut")
                .somewhereText(.sm)
                .foregroundStyle(SomewhereColor.textMuted)
            if canClear {
                Button(action: recorder.clear) {
                    SomewhereIcon(.closeCircleFill)
                        .foregroundStyle(SomewhereColor.textMuted)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.somewhereIconPress)
                .accessibilityLabel("Clear shortcut")
                .help("Clear shortcut")
            }
        }
        .padding(.leading, SomewhereSpacing.s3)
        .padding(.trailing, canClear ? SomewhereSpacing.s1 * 1.5 : SomewhereSpacing.s3)
        .frame(height: SomewhereKeyCapSize.side)
        .background(shape.fill(SomewhereColor.bg))
        .overlay { shape.inset(by: -SomewhereStroke.hairline).strokeBorder(SomewhereColor.brand, lineWidth: SomewhereStroke.hairline) }
        .fixedSize()
    }

    private func start() {
        // Recording ends when its window loses the keyboard, so it can't start without one.
        guard let window = NSApp.keyWindow else { return }
        recorder.start(shortcut, in: window)
    }
}
