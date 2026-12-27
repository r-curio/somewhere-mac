import SwiftUI

enum SelectionBarMetrics {
    static let padding = SomewhereSpacing.s1
    /// How much of the grid shows through, under the blur.
    static let fill = 0.9
    /// The brand colour behind the button under the pointer.
    static let highlight = 0.08

    /// A button at rest, and showing its name. Each opens to the same width, so the bar keeps
    /// its size while the pointer goes from one to the next.
    static let closedWidth = SomewhereControlSize.regular.height
    static let openWidth: CGFloat = 100
    static let gap: CGFloat = 2
    static let newSpaceWidth = SomewhereSpacing.s9 * 4

    // Motion.
    static let grow = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.32)
    /// The name waits until there is room for it, and is gone before the room is.
    static let nameIn = Animation.easeOut(duration: 0.2).delay(0.06)
    static let nameOut = Animation.easeOut(duration: 0.1)
    static let nameShift: CGFloat = 4
    static let pressedScale: CGFloat = 0.9
    static let swap = Animation.spring(duration: 0.3, bounce: 0.4)
    static let swapScale: CGFloat = 0.6
    /// Slipping off the edge for a moment doesn't close it.
    static let closeDelay = Duration.milliseconds(90)
    static let arrive = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.24)
    static let leave = Animation.easeOut(duration: 0.16)
    static let rise: CGFloat = 10
    static let arrivalScale: CGFloat = 0.98

    /// Where the highlight goes once button `index` is open.
    static func highlightOffset(of index: Int) -> CGFloat { CGFloat(index) * (closedWidth + gap) }

    /// The button at `x` in the row, or `nil` between two of them.
    static func button(at x: CGFloat, count: Int, open: Int?) -> Int? {
        var left: CGFloat = 0
        for index in 0..<count {
            let right = left + (index == open ? openWidth : closedWidth)
            if x >= left, x < right { return index }
            left = right + gap
        }
        return nil
    }
}

struct BarAction {
    let name: String
    /// What it does in full, for VoiceOver and as help.
    let hint: String
    let icon: SomewhereIconName
    let isQuiet: Bool
    /// Gets the button's own view, for a menu to open from.
    let perform: (NSView?) -> Void

    init(_ name: String, hint: String? = nil, icon: SomewhereIconName, isQuiet: Bool = false, perform: @escaping (NSView?) -> Void) {
        self.name = name
        self.hint = hint ?? name
        self.icon = icon
        self.isQuiet = isQuiet
        self.perform = perform
    }
}

/// A frosted bar of icons. The one under the pointer grows to show its name, and stays open
/// until the pointer leaves the bar.
struct GrowingBar<Title: View>: View {
    let actions: [BarAction]
    @ViewBuilder let title: Title

    @State private var open: Int?
    @State private var closing: Task<Void, Never>?
    @State private var isPerforming = false
    @FocusState private var focused: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: SomewhereSpacing.s2) {
            title.padding(.leading, SomewhereSpacing.s3)
            buttons
        }
        .padding(SelectionBarMetrics.padding)
        .background(SomewhereColor.bg.opacity(SelectionBarMetrics.fill))
        .background(.regularMaterial)
        .clipShape(cardShape)
        .overlay(cardShape.strokeBorder(SomewhereColor.borderStrong, lineWidth: SomewhereStroke.hairline))
        .contentShape(cardShape)
        .fixedSize()
        .onHover { if $0 { stay() } else { leave() } }
        .onChange(of: focused) { _, focused in
            if let focused { grow(focused) } else { leave() }
        }
        .onChange(of: actions.count) { open = nil }
        .onDisappear { closing?.cancel() }
    }

    private var buttons: some View {
        HStack(spacing: SelectionBarMetrics.gap) {
            ForEach(Array(actions.enumerated()), id: \.offset) { index, action in
                GrowingButton(action: action, isOpen: open == index) { perform(action, from: $0) }
                    .focused($focused, equals: index)
            }
        }
        .background(alignment: .leading) {
            if let open {
                RoundedRectangle(cornerRadius: SomewhereRadius.sm, style: .continuous)
                    .fill(SomewhereColor.brand.opacity(SelectionBarMetrics.highlight))
                    // Grows where it is when the bar was at rest, and slides when it wasn't.
                    .transition(.modifier(
                        active: HighlightWidth(width: SelectionBarMetrics.closedWidth, opacity: 0),
                        identity: HighlightWidth(width: SelectionBarMetrics.openWidth, opacity: 1)
                    ))
                    .offset(x: SelectionBarMetrics.highlightOffset(of: open))
            }
        }
        // The highlight comes in where the row is now, not where it will be once the bar has grown.
        .geometryGroup()
        // One place to follow the pointer from, rather than each button noticing it come and go while they move.
        .onContinuousHover { phase in
            guard case .active(let point) = phase else { return }
            if let index = SelectionBarMetrics.button(at: point.x, count: actions.count, open: open) { grow(index) }
        }
    }

    private func perform(_ action: BarAction, from anchor: NSView?) {
        // A menu holds on until it closes, with its button still showing what it belongs to.
        isPerforming = true
        action.perform(anchor)
        isPerforming = false
        // The pointer may have left with the menu open, unnoticed.
        if let anchor, !anchor.isUnderPointer { leave() }
    }

    private func grow(_ index: Int) {
        stay()
        guard open != index else { return }
        withAnimation(reduceMotion ? nil : SelectionBarMetrics.grow) { open = index }
    }

    private func stay() {
        closing?.cancel()
        closing = nil
    }

    private func leave() {
        guard !isPerforming else { return }
        stay()
        closing = Task {
            try? await Task.sleep(for: SelectionBarMetrics.closeDelay)
            guard !Task.isCancelled, !isPerforming else { return }
            // Back to the button the keyboard is on, if any.
            withAnimation(reduceMotion ? nil : SelectionBarMetrics.grow) { open = focused }
        }
    }
}

private struct HighlightWidth: ViewModifier {
    let width: CGFloat
    let opacity: Double

    func body(content: Content) -> some View {
        content.frame(width: width).opacity(opacity)
    }
}

private struct GrowingButton: View {
    let action: BarAction
    let isOpen: Bool
    let perform: (NSView?) -> Void

    @State private var nameWidth: CGFloat = 0
    @State private var anchor = MenuAnchor.Box()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button { perform(anchor.view) } label: {
            HStack(spacing: .zero) {
                icon
                Text(action.name)
                    .somewhereText(SomewhereTextStyle.sm.weight(.medium))
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.leading, SomewhereSpacing.s2)
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { nameWidth = $0 }
                    .animation(reduceMotion ? nil : isOpen ? SelectionBarMetrics.nameIn : SelectionBarMetrics.nameOut) {
                        $0.opacity(isOpen ? 1 : 0).offset(x: isOpen || reduceMotion ? 0 : -SelectionBarMetrics.nameShift)
                    }
                    .frame(width: isOpen ? nameWidth : 0, alignment: .leading)
            }
            .foregroundStyle(action.isQuiet && !isOpen ? SomewhereColor.textMuted : SomewhereColor.text)
            .frame(width: isOpen ? SelectionBarMetrics.openWidth : SelectionBarMetrics.closedWidth, height: SomewhereControlSize.regular.height)
            .contentShape(Rectangle())
        }
        .buttonStyle(GrowingButtonStyle())
        .background(MenuAnchor(box: anchor))
        .accessibilityLabel(action.hint)
        .help(action.hint)
    }

    private var icon: some View {
        ZStack {
            SomewhereIcon(action.icon, size: action.isQuiet ? SomewhereIconSize.menuArrow : SomewhereIconSize.regular)
                .id(action.icon)
                .transition(.scale(scale: SelectionBarMetrics.swapScale).combined(with: .opacity))
        }
        .animation(reduceMotion ? nil : SelectionBarMetrics.swap, value: action.icon)
        .modifier(PressedIcon())
        .accessibilityHidden(true)
    }
}

private extension EnvironmentValues {
    @Entry var isBarButtonPressed = false
}

/// Only the icon gives when pressed, so the bar holds still.
private struct GrowingButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.environment(\.isBarButtonPressed, configuration.isPressed)
    }
}

private struct PressedIcon: ViewModifier {
    @Environment(\.isBarButtonPressed) private var isPressed
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(isPressed && !reduceMotion ? SelectionBarMetrics.pressedScale : 1)
            .opacity(isPressed ? SomewhereOpacity.muted : SomewhereOpacity.full)
            .animation(.easeOut(duration: SomewhereMotion.quick), value: isPressed)
    }
}

/// The AppKit view behind a button, for opening a menu from it.
private struct MenuAnchor: NSViewRepresentable {
    final class Box {
        weak var view: NSView?
    }

    let box: Box

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        box.view = view
        return view
    }

    func updateNSView(_ view: NSView, context: Context) { box.view = view }
}

private extension NSView {
    var isUnderPointer: Bool {
        guard let window else { return false }
        return bounds.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil))
    }
}

extension AnyTransition {
    /// Up into place, and back down a little faster.
    static func selectionBar(reduceMotion: Bool) -> AnyTransition {
        guard !reduceMotion else { return .identity }
        let away = AnyTransition.opacity
            .combined(with: .offset(y: SelectionBarMetrics.rise))
            .combined(with: .scale(scale: SelectionBarMetrics.arrivalScale))
        return .asymmetric(insertion: away.animation(SelectionBarMetrics.arrive), removal: away.animation(SelectionBarMetrics.leave))
    }
}
