import SwiftUI

/// A slider from zero to one.
struct SomewhereSlider: View {
    let label: String
    @Binding var value: CGFloat
    /// Called when a drag starts and again when it ends.
    var onDrag: (Bool) -> Void = { _ in }

    @Environment(\.isEnabled) private var isEnabled
    @State private var isDragging = false

    var body: some View {
        let travel = SomewhereSliderSize.width - SomewhereSliderSize.thumb
        let offset = travel * min(max(value, .zero), SomewhereOpacity.full)
        ZStack(alignment: .leading) {
            Capsule()
                .fill(isEnabled ? SomewhereColor.track : SomewhereColor.trackOff)
                .frame(height: SomewhereSliderSize.track)
            Capsule()
                .fill(isEnabled ? SomewhereColor.brand : SomewhereColor.track)
                .frame(width: offset + SomewhereSliderSize.thumb / 2, height: SomewhereSliderSize.track)
            Circle()
                .fill(SomewhereColor.bg)
                .overlay(Circle().strokeBorder(isEnabled ? SomewhereColor.brand : SomewhereColor.track, lineWidth: SomewhereStroke.thumb))
                .frame(width: SomewhereSliderSize.thumb, height: SomewhereSliderSize.thumb)
                .offset(x: offset)
        }
        // The keys move it in steps. Under the pointer it keeps up.
        .animatesLayout(isDragging ? nil : .somewhereQuick, with: value)
        .animation(.somewhereQuick, value: isEnabled)
        .frame(width: SomewhereSliderSize.width, height: SomewhereControlSize.regular.height)
        .contentShape(Rectangle())
        .background(WindowDragBlocker())
        .gesture(
            DragGesture(minimumDistance: .zero)
                .onChanged { drag in
                    if !isDragging {
                        isDragging = true
                        onDrag(true)
                    }
                    value = min(max((drag.location.x - SomewhereSliderSize.thumb / 2) / travel, .zero), SomewhereOpacity.full)
                }
                .onEnded { _ in
                    isDragging = false
                    onDrag(false)
                }
        )
        .help(label)
        .accessibilityRepresentation {
            Slider(value: $value, in: .zero...SomewhereOpacity.full, onEditingChanged: onDrag) { Text(label) }
        }
    }
}

/// The toolbar lies partly under the title bar, where a drag would move the window.
private struct WindowDragBlocker: NSViewRepresentable {
    final class Blocker: NSView {
        override var mouseDownCanMoveWindow: Bool { false }
    }

    func makeNSView(context: Context) -> Blocker { Blocker() }
    func updateNSView(_ view: Blocker, context: Context) {}
}
