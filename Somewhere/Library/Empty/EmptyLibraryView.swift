import KeyboardShortcuts
import SwiftUI

/// What an empty place says and shows. A library with nothing in it yet also shows how to start.
struct EmptyLibraryView: View {
    let model: LibraryModel

    var body: some View {
        // Saves can be left in the Trash when the library itself is empty.
        if model.items.isEmpty, model.section != .trash {
            FirstSaveView(model: model)
        } else if let kind {
            EmptyPlaceView(model: model, kind: kind, lines: lines)
                // Each place starts afresh: its pieces arrive, and the pointer is nowhere yet.
                .id(kind)
        } else {
            // Words alone, which wrap when the window is narrow.
            VStack(spacing: .zero) {
                ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                    Text(line)
                        .somewhereText(.display)
                        .foregroundStyle(index == 0 ? SomewhereColor.text : SomewhereColor.textSubtle)
                }
            }
            .multilineTextAlignment(.center)
            .padding(LibraryMetrics.contentPadding)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// The scene a place shows over its words. Every save and a single tag show words alone.
    private var kind: EmptyScene.Kind? {
        switch model.section {
        case .inbox: .filed
        case .favorites: .favorites
        case .tags: .tags
        case .trash: .trash
        case .space: .space
        case .all, .tag: nil
        }
    }

    private var lines: [String] {
        switch model.section {
        case .inbox:
            return [String(localized: "All sorted"), String(localized: "Nothing left in Unsorted")]
        case .favorites:
            return [String(localized: "No favorites yet")]
        case .tags:
            return [String(localized: "No tags yet")]
        case .trash:
            return [String(localized: "Trash is empty")]
        case .all, .space, .tag:
            return [String(localized: "Nothing here yet")]
        }
    }
}

/// A place's words: the first line says it, and any after are quieter.
struct EmptyTitle: View {
    let lines: [String]
    let style: SomewhereTextStyle

    var body: some View {
        VStack(spacing: .zero) {
            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                Text(line)
                    .somewhereText(style)
                    .foregroundStyle(index == 0 ? SomewhereColor.text : SomewhereColor.textSubtle)
                    .lineLimit(1)
                    .fixedSize()
                    .frame(height: style.leading)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// A pile of saves, and the two ways to make a first one.
private struct FirstSaveView: View {
    let model: LibraryModel

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shortcut = SomewhereShortcut.screenshot.keys
    /// Followed over the whole view, so the pile feels the pointer on its way in.
    @State private var pointer: CGPoint?

    var body: some View {
        GeometryReader { proxy in
            let layout = EmptyPlaceLayout.firstSave(size: proxy.size)
            VStack(spacing: layout.gap) {
                EmptySceneView(
                    scene: .pile, pointer: pointer.flatMap(layout.scenePoint),
                    scale: layout.scale, isStill: reduceMotion, hasLanded: model.seenEmptyScenes.contains(.pile)
                )
                EmptyTitle(lines: [EmptyPlaceLayout.firstSaveTitle], style: layout.titleStyle)
                HStack(spacing: SomewhereSpacing.s2) {
                    Button("Add files") { FilePicker.addFiles(to: model) }
                        .buttonStyle(.somewhere(.primary))
                    Button { AppActions.shared.perform(.takeScreenshot) } label: {
                        HStack(spacing: SomewhereSpacing.s3) {
                            Text("Take a screenshot")
                            if let shortcut {
                                Text(shortcut)
                                    .somewhereText(.sm)
                                    .foregroundStyle(SomewhereColor.textMuted)
                            }
                        }
                    }
                    .buttonStyle(.somewhere())
                    .background(SomewhereColor.bg, in: RoundedRectangle(cornerRadius: SomewhereRadius.sm, style: .continuous))
                    .accessibilityLabel("Take a screenshot")
                    .accessibilityValue(shortcut ?? "")
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .followsPointer($pointer)
            // Cards pushed upwards stop at the toolbar.
            .clipped()
        }
        .onDisappear { model.seenEmptyScenes.insert(.pile) }
        // Shortcuts are kept in the defaults, and KeyboardShortcuts doesn't share its own notice of a change.
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification).receive(on: DispatchQueue.main)) { _ in
            shortcut = SomewhereShortcut.screenshot.keys
        }
    }
}

/// A place that has saves elsewhere but none of its own: its scene, and its words.
private struct EmptyPlaceView: View {
    let model: LibraryModel
    let kind: EmptyScene.Kind
    let lines: [String]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Followed over the whole view, so the scene feels the pointer on its way in.
    @State private var pointer: CGPoint?

    var body: some View {
        GeometryReader { proxy in
            Group {
                if let scene = EmptyScene.standard(kind) {
                    let layout = EmptyPlaceLayout(size: proxy.size, scene: scene, titles: lines)
                    VStack(spacing: layout.gap) {
                        sceneView(scene, pointer: pointer.flatMap(layout.scenePoint), scale: layout.scale)
                        EmptyTitle(lines: lines, style: layout.titleStyle)
                    }
                } else {
                    // A Space: its saves wait at the edges of the whole sheet, around the words.
                    let layout = EmptyRoomLayout(size: proxy.size, titles: lines)
                    ZStack {
                        if layout.scale > 0 {
                            sceneView(.room(size: layout.scene), pointer: pointer.flatMap(layout.scenePoint), scale: layout.scale)
                        }
                        EmptyTitle(lines: lines, style: layout.titleStyle)
                    }
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .followsPointer($pointer)
            // Pieces that leave the sheet stop at its edges.
            .clipped()
        }
        .onDisappear { model.seenEmptyScenes.insert(kind) }
    }

    private func sceneView(_ scene: EmptyScene, pointer: CGPoint?, scale: CGFloat) -> some View {
        EmptySceneView(scene: scene, pointer: pointer, scale: scale, isStill: reduceMotion, hasLanded: model.seenEmptyScenes.contains(kind))
    }
}

/// Keeps `pointer` where the pointer is over the view, and `nil` while it is away.
private struct PointerFollower: ViewModifier {
    @Binding var pointer: CGPoint?
    @Environment(\.controlActiveState) private var windowState

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                if case .active(let point) = phase { pointer = point } else { pointer = nil }
            }
            // No exit arrives for a pointer that was over the view when the window lost the keyboard.
            .onChange(of: windowState) { _, state in
                if state != .key { pointer = nil }
            }
    }
}

extension View {
    func followsPointer(_ pointer: Binding<CGPoint?>) -> some View {
        modifier(PointerFollower(pointer: pointer))
    }
}

extension SomewhereShortcut {
    /// The keys set now, such as ⌥⌘4. `nil` when the shortcut has been cleared.
    @MainActor
    var keys: String? { KeyboardShortcuts.getShortcut(for: name)?.description }
}

/// Fits a scene, the title and any buttons into the space there is. The gaps give way first, then
/// the scene gets smaller. The title only shrinks when the window is too narrow for it.
struct EmptyPlaceLayout: Equatable {
    static let firstSaveTitle = String(localized: "Start with anything")

    let gap: CGFloat
    let scale: CGFloat
    let titleStyle: SomewhereTextStyle
    /// The scene's top left corner, from the view's.
    let artOrigin: CGPoint
    /// The scene at full scale.
    private let scene: CGSize

    var art: CGSize {
        CGSize(width: scene.width * scale, height: scene.height * scale)
    }

    /// A point in the view, as the scene measures it: from its own top left, at full scale.
    func scenePoint(_ point: CGPoint) -> CGPoint? {
        scale > 0 ? CGPoint(x: (point.x - artOrigin.x) / scale, y: (point.y - artOrigin.y) / scale) : nil
    }

    /// The empty library: the pile, its title and the two buttons.
    @MainActor static func firstSave(size: CGSize) -> EmptyPlaceLayout {
        EmptyPlaceLayout(size: size, scene: .pile, titles: [firstSaveTitle], rows: [SomewhereControlSize.regular.height])
    }

    /// `rows` are the heights of what stands below the title, such as buttons.
    @MainActor init(size: CGSize, scene: EmptyScene, titles: [String], rows: [CGFloat] = []) {
        let room = max(0, size.width - LibraryMetrics.contentPadding * 2)
        titleStyle = EmptyTitleFit.style(for: titles, room: room)
        self.scene = scene.size

        let full = scene.kind.fullScale
        let spare = size.height - titleStyle.leading * CGFloat(titles.count) - rows.reduce(0, +)
        // The scene, the title, and the rows.
        let parts = CGFloat(2 + rows.count)
        // Above the scene, between the parts, and below the last.
        let gaps = parts + 1
        gap = min(SomewhereSpacing.s6, max(SomewhereSpacing.s4, (spare - scene.size.height * full) / gaps))
        scale = min(full, max(0, spare - gap * gaps) / scene.size.height, room / scene.size.width)
        // The parts are centred as one.
        artOrigin = CGPoint(x: (size.width - scene.size.width * scale) / 2, y: (spare - gap * (parts - 1) - scene.size.height * scale) / 2)
    }
}

/// Fits a Space's scene to the sheet it fills. The saves shrink with a small sheet, and the title
/// stays between the ones waiting at each side.
struct EmptyRoomLayout: Equatable {
    let scale: CGFloat
    let titleStyle: SomewhereTextStyle
    /// The sheet, as the scene measures it.
    let scene: CGSize

    /// A point in the view, as the scene measures it.
    func scenePoint(_ point: CGPoint) -> CGPoint? {
        scale > 0 ? CGPoint(x: point.x / scale, y: point.y / scale) : nil
    }

    @MainActor init(size: CGSize, titles: [String]) {
        let full = EmptyScene.Room.full
        scale = max(0, min(1, size.width / full.width, size.height / full.height))
        scene = scale > 0 ? CGSize(width: size.width / scale, height: size.height / scale) : .zero
        titleStyle = EmptyTitleFit.style(for: titles, room: size.width - (EmptyScene.Room.peek * scale + SomewhereSpacing.s4) * 2)
    }
}

/// The display style, made smaller when the widest line would not fit.
enum EmptyTitleFit {
    @MainActor static func style(for lines: [String], room: CGFloat) -> SomewhereTextStyle {
        let full = SomewhereTextStyle.display
        let widest = lines.map(width).max() ?? 0
        let scale = widest > 0 ? min(1, max(0, room) / widest) : 1
        return SomewhereTextStyle(family: full.family, size: full.size * scale, leading: full.leading * scale, tracking: full.tracking, weight: full.weight)
    }

    /// Lines are measured once: the layout is worked out again each time the pointer moves.
    @MainActor private static var widths: [String: CGFloat] = [:]

    @MainActor private static func width(of line: String) -> CGFloat {
        if let width = widths[line] { return width }
        let style = SomewhereTextStyle.display
        let width = NSAttributedString(string: line, attributes: [.font: style.nsFont, .kern: style.trackingPoints]).size().width
        widths[line] = width
        return width
    }
}
