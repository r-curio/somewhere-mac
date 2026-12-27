import KeyboardShortcuts
import SwiftUI

/// The first steps, on a sheet that fills the window. See `Welcome`.
struct WelcomeView: View {
    let model: LibraryModel
    let step: Welcome.Step

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.somewhereTheme) private var theme
    /// Followed over the whole sheet, so the saves feel the pointer on its way in.
    @State private var pointer: CGPoint?

    var body: some View {
        GeometryReader { proxy in
            Group {
                switch step {
                case .save: saves(in: proxy.size)
                case .screenshot, .examples: pile(in: proxy.size)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .followsPointer($pointer)
            .clipped()
        }
        .background(SomewhereColor.sheet)
        .clipShape(RoundedRectangle(cornerRadius: SomewhereRadius.lg, style: .continuous))
        .environment(\.colorScheme, .light)
        .padding(LibraryMetrics.sheetInset)
        // Into the title bar, around the window buttons.
        .ignoresSafeArea(edges: .top)
        .background(theme.window.color.ignoresSafeArea())
        .animation(reduceMotion ? nil : .easeOut(duration: SomewhereMotion.fold), value: step)
    }

    /// Saves wait at the edges of the sheet, around the words.
    private func saves(in size: CGSize) -> some View {
        let layout = EmptyRoomLayout(size: size, titles: step.titles)
        return ZStack {
            if layout.scale > 0 {
                EmptySceneView(
                    scene: .room(size: layout.scene), pointer: pointer.flatMap(layout.scenePoint),
                    scale: layout.scale, isStill: reduceMotion, hasLanded: false
                )
            }
            VStack(spacing: SomewhereSpacing.s6) {
                EmptyTitle(lines: step.titles, style: layout.titleStyle)
                keys
                buttons
            }
        }
    }

    /// The pile the examples are made from. For the screenshot it is a screen with a part picked out.
    private func pile(in size: CGSize) -> some View {
        let isScreen = step == .screenshot
        let rows = isScreen ? [SomewhereKeyCaps.Size.large.side, SomewhereControlSize.regular.height] : [SomewhereControlSize.regular.height]
        let layout = EmptyPlaceLayout(size: size, scene: .pile, titles: step.titles, rows: rows)
        return VStack(spacing: layout.gap) {
            EmptySceneView(
                scene: .pile, pointer: isScreen ? nil : pointer.flatMap(layout.scenePoint),
                scale: layout.scale, isStill: reduceMotion, hasLanded: false
            )
            .overlay {
                if isScreen { PickedRegion(scale: layout.scale, isStill: reduceMotion).transition(.opacity) }
            }
            EmptyTitle(lines: step.titles, style: layout.titleStyle)
            if isScreen { keys }
            buttons
        }
        // The library it opens on shows the same pile, which is there already.
        .onDisappear { model.seenEmptyScenes.insert(.pile) }
    }

    /// The shortcut to try. Clicking it does the same.
    @ViewBuilder private var keys: some View {
        if let shortcut = step.shortcut, let keys = KeyboardShortcuts.getShortcut(for: shortcut.name)?.keys {
            Button { AppActions.shared.perform(shortcut.action) } label: {
                SomewhereKeyCaps(keys: keys, size: .large)
            }
            .buttonStyle(.somewherePress)
            .accessibilityLabel(shortcut.setting.title)
            .accessibilityValue(keys.joined(separator: " "))
        }
    }

    private var buttons: some View {
        HStack(spacing: SomewhereSpacing.s2) {
            if step == .examples {
                button("Start empty") { model.welcome.finish() }
                Button { Task { await model.addExamples() } } label: {
                    SomewhereSwappingLabel(
                        title: String(localized: "Add examples"), other: String(localized: "Adding"),
                        showsOther: model.welcome.isAddingExamples
                    )
                }
                    .buttonStyle(.somewhere(.primary))
                    .keyboardShortcut(.defaultAction)
            } else {
                button("Skip") { model.welcome.finish() }
                Button("Continue") { model.welcome.next() }
                    .buttonStyle(.somewhere(.primary))
                    .keyboardShortcut(.defaultAction)
            }
        }
        .disabled(model.welcome.isAddingExamples)
    }

    private func button(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(.somewhere())
            // Saves can pass under it.
            .background(SomewhereColor.bg, in: RoundedRectangle(cornerRadius: SomewhereRadius.sm, style: .continuous))
    }
}

extension Welcome.Step {
    var titles: [String] {
        switch self {
        case .save: [String(localized: "Save anything"), String(localized: "from any app")]
        case .screenshot: [String(localized: "Or any part"), String(localized: "of your screen")]
        case .examples: [String(localized: "Start with these"), String(localized: "or start empty")]
        }
    }

    var shortcut: SomewhereShortcut? {
        switch self {
        case .save: .saveAnything
        case .screenshot: .screenshot
        case .examples: nil
        }
    }
}

/// Dims the pile as taking a screenshot dims the screen, and drags out a part of it.
private struct PickedRegion: View {
    let scale: CGFloat
    let isStill: Bool

    @State private var isPicked = false

    /// Around the print, in the pile's own points.
    private static let region: CGRect = {
        let card = SavePile.standard[.print]
        let size = CGSize(width: card.size.width + SomewhereSpacing.s7, height: card.size.height + SomewhereSpacing.s5)
        return CGRect(x: card.centre.x - size.width / 2, y: card.centre.y - size.height / 2, width: size.width, height: size.height)
            .intersection(CGRect(origin: .zero, size: SavePile.size).insetBy(dx: SomewhereSpacing.s1, dy: SomewhereSpacing.s1))
    }()

    var body: some View {
        let region = Self.region.applying(CGAffineTransform(scaleX: scale, y: scale))
        let progress: CGFloat = isPicked ? 1 : 0
        ZStack {
            Dimming(region: region, progress: progress)
                .fill(Color(nsColor: RegionSelectionOverlay.dim), style: FillStyle(eoFill: true))
            Outline(region: region, progress: progress)
                .stroke(SomewhereColor.onDark, lineWidth: SomewhereStroke.hairline)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            // After the pile has landed.
            withAnimation(isStill ? nil : .easeInOut(duration: 0.7).delay(0.9)) { isPicked = true }
        }
    }
}

private extension CGRect {
    /// Dragged out this much of the way, from its top left.
    func dragged(_ progress: CGFloat) -> CGRect {
        CGRect(x: minX, y: minY, width: width * progress, height: height * progress)
    }
}

/// The whole screen but for the part picked out. Filled even-odd, which leaves that part clear.
private struct Dimming: Shape {
    let region: CGRect
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path(roundedRect: rect, cornerRadius: SomewhereRadius.md, style: .continuous)
        path.addRect(region.dragged(progress))
        return path
    }
}

private struct Outline: Shape {
    let region: CGRect
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path { Path(region.dragged(progress)) }
}
