import CoreGraphics
import Foundation

/// What an empty place shows with its title: a few saves, drawn as the grid draws them, that answer
/// the pointer in a way that suits the place. Laid out as in `design/empty-states/empty-state-family.html`.
///
/// Every size is at full scale and every point is from the scene's top left. The view draws the
/// whole scene smaller when it must.
struct EmptyScene {
    enum Kind: Hashable, Sendable {
        /// An empty library: a pile that parts around the pointer.
        case pile
        /// Unsorted: every save filed under a Space. The pointer knocks the near ones out of line.
        case filed
        /// Favorites: the save nearest the pointer takes the star.
        case favorites
        /// Tags: a tag brings its saves forward, and a save lights its tags.
        case tags
        /// Trash: blank sheets that drift from the pointer.
        case trash
        /// A Space: saves waiting at the edges of the sheet, which lean in toward the pointer.
        case space
    }

    /// How a piece stands, apart from its place and tilt at rest.
    struct Pose: Equatable {
        var offset = CGSize.zero
        /// Degrees clockwise.
        var turn: CGFloat = 0
        var scale: CGFloat = 1
        /// How much of the sheet's colour covers a save that has stepped back. It stays solid over the ones behind.
        var wash: Double = 0
        var isStarred = false
        /// A tag that is pointed at, or belongs to the save that is.
        var isLit = false
        /// Drawn over the others.
        var isForward = false
    }

    struct Piece: Identifiable {
        enum Content {
            case save(Item, CardPicture?)
            /// A sheet with nothing on it.
            case sheet
            case tag(String, count: Int)
            case space(SomewhereIconName, String, count: Int)
        }

        /// Its place in the scene, from the back. Pieces arrive in this order.
        let id: Int
        let content: Content
        let size: CGSize
        /// Its middle at rest.
        let centre: CGPoint
        /// Degrees clockwise, at rest.
        var tilt: CGFloat = 0
        /// The tags a save carries. A tag carries its own name.
        var tags: [String] = []
        /// Where it waits before it arrives. Pieces with nowhere to come from are there from the start.
        var entry = Pose()

        var isSave: Bool { if case .save = content { true } else { false } }
        var isTag: Bool { if case .tag = content { true } else { false } }

        /// Whether a point is on it, or within `margin` of it. Tilt is left out: it is slight.
        func holds(_ point: CGPoint, margin: CGSize = .zero) -> Bool {
            abs(point.x - centre.x) < size.width / 2 + margin.width && abs(point.y - centre.y) < size.height / 2 + margin.height
        }
    }

    /// How quickly a spring answers, and how soon it settles.
    struct Spring: Equatable {
        let response: Double
        let damping: Double
    }

    let kind: Kind
    let size: CGSize
    let pieces: [Piece]
}

// MARK: - How each place moves

extension EmptyScene.Kind {
    /// Moving and turning are sprung apart, so a piece wobbles as it settles.
    var giving: EmptyScene.Spring {
        switch self {
        case .pile: EmptyScene.Spring(response: 0.57, damping: 0.55)
        // Loose paper: slow to leave and slow to come back.
        case .trash: EmptyScene.Spring(response: 0.93, damping: 0.55)
        case .space: EmptyScene.Spring(response: 0.6, damping: 0.62)
        case .filed, .favorites, .tags: EmptyScene.Spring(response: 0.51, damping: 0.57)
        }
    }

    var turning: EmptyScene.Spring {
        switch self {
        case .pile: EmptyScene.Spring(response: 0.7, damping: 0.48)
        case .trash: EmptyScene.Spring(response: 1.08, damping: 0.47)
        case .space: EmptyScene.Spring(response: 0.7, damping: 0.56)
        case .filed, .favorites, .tags: EmptyScene.Spring(response: 0.66, damping: 0.47)
        }
    }

    /// How long before the first piece arrives, and between one and the next.
    var arrival: (wait: Duration, gap: Duration) {
        switch self {
        case .pile: (.milliseconds(140), .milliseconds(65))
        // Long enough to see the loose pile before it is sorted.
        case .filed: (.milliseconds(520), .milliseconds(105))
        case .favorites: (.milliseconds(80), .milliseconds(55))
        case .tags: (.milliseconds(80), .milliseconds(45))
        case .trash: (.milliseconds(80), .milliseconds(70))
        case .space: (.milliseconds(100), .milliseconds(70))
        }
    }

    /// Pieces show where they wait, so the way they arrive is seen from the start: the loose pile
    /// that gets filed, and the saves that slide in from outside the sheet.
    var waitsInSight: Bool { self == .filed || self == .space }

    /// The quieter places are drawn smaller than the pile, even with room to spare.
    var fullScale: CGFloat {
        switch self {
        case .filed: 0.9
        case .trash: 0.86
        case .pile, .favorites, .tags, .space: 1
        }
    }
}

extension EmptyScene {
    enum Filed {
        static let reach: CGFloat = 210
        static let force: CGFloat = 96
        static let turn: CGFloat = 0.15
        static let sink: CGFloat = 0.4
        /// Where the front save of each Space stands, above its name.
        static let floor: CGFloat = 56
        /// How much of each save behind shows: its padding and one line of words.
        static let step = SomewhereSpacing.s4 + SomewhereLeading.base
        static let label = CGSize(width: 160, height: SomewhereControlSize.regular.height)
        static let labelFoot = SomewhereSpacing.s1
    }

    enum Favorites {
        /// The save that wears the star while the pointer is away.
        static let home = 1
        static let lift: CGFloat = 16
        static let grown: CGFloat = 1.06
        static let shrunk: CGFloat = 0.97
        static let wash = 0.5
        /// The saves stand in a row, so how far along the pointer is counts for more than how high.
        static let height: CGFloat = 0.4
    }

    enum Tags {
        static let lift: CGFloat = 30
        static let sink: CGFloat = 8
        static let wash = 0.62
        /// A save lifts less when it is only pointed at.
        static let hover: CGFloat = 18
        static let rowLift: CGFloat = 7
        static let row = CGSize(width: 136, height: SomewhereControlSize.regular.height)
        /// A tag answers from a little way off, so the pointer need not be exact.
        static let margin = CGSize(width: SomewhereSpacing.s2, height: SomewhereSpacing.s6)
    }

    enum Trash {
        static let reach: CGFloat = 300
        static let force: CGFloat = 170
        static let turn: CGFloat = 0.12
        static let sink: CGFloat = 0.5
    }

    enum Room {
        static let reach: CGFloat = 480
        /// The furthest a save comes in, with the pointer right beside it.
        static let pull: CGFloat = 190
        /// A save stops this much of the way to the pointer, so it never sits under it.
        static let hold: CGFloat = 0.72
        /// Pulled this far, a save has straightened.
        static let straight: CGFloat = 120
        /// Where the saves wait before they slide in: this far outside the sheet.
        static let outside: CGFloat = 190
        /// How far the furthest save reaches into the sheet at rest. The title keeps clear of it.
        static let peek: CGFloat = 124
        /// The sheet at which the saves are drawn full size. On a smaller one they shrink with it.
        static let full = CGSize(width: 960, height: 700)
    }

    /// How far below their places pieces wait in the places where they simply rise in.
    static let rise: CGFloat = 26

    /// How every piece stands with the pointer at `pointer`, or away. In the order of `pieces`.
    func poses(pointer: CGPoint?) -> [Pose] {
        switch kind {
        case .pile:
            pieces.map { Self.shoved($0, from: pointer, reach: SavePile.reach, force: SavePile.force, turn: SavePile.turn, sink: SavePile.sink) }
        case .filed:
            // The Spaces' names stay put.
            pieces.map { $0.isSave ? Self.shoved($0, from: pointer, reach: Filed.reach, force: Filed.force, turn: Filed.turn, sink: Filed.sink) : Pose() }
        case .trash:
            pieces.map { Self.shoved($0, from: pointer, reach: Trash.reach, force: Trash.force, turn: Trash.turn, sink: Trash.sink) }
        case .favorites:
            chosen(by: pointer)
        case .tags:
            gathered(by: pointer)
        case .space:
            pieces.map { Self.drawnIn($0, toward: pointer) }
        }
    }

    private static func shoved(_ piece: Piece, from pointer: CGPoint?, reach: CGFloat, force: CGFloat, turn: CGFloat, sink: CGFloat) -> Pose {
        let push = SavePile.push(at: piece.centre, from: pointer, reach: reach, force: force, turn: turn, sink: sink)
        return Pose(offset: push.offset, turn: push.turn)
    }

    /// The save nearest the pointer steps forward, straightens and takes the star. The rest step back.
    private func chosen(by pointer: CGPoint?) -> [Pose] {
        let nearest = pointer.flatMap { pointer in
            pieces.min { a, b in
                hypot(a.centre.x - pointer.x, (a.centre.y - pointer.y) * Favorites.height) < hypot(b.centre.x - pointer.x, (b.centre.y - pointer.y) * Favorites.height)
            }?.id
        }
        let chosen = nearest ?? Favorites.home
        return pieces.map { piece in
            piece.id == chosen
                ? Pose(offset: CGSize(width: 0, height: -Favorites.lift), turn: -piece.tilt, scale: Favorites.grown, isStarred: true, isForward: true)
                : Pose(scale: Favorites.shrunk, wash: Favorites.wash)
        }
    }

    /// On a tag, the saves that carry it step forward and the rest step back. On a save, its tags light.
    private func gathered(by pointer: CGPoint?) -> [Pose] {
        // The last one found is the one on top.
        let tag = pointer.flatMap { pointer in pieces.last { $0.isTag && $0.holds(pointer, margin: Tags.margin) } }?.tags.first
        let save = tag == nil ? pointer.flatMap { pointer in pieces.last { $0.isSave && $0.holds(pointer) } } : nil
        return pieces.map { piece in
            if piece.isTag {
                let isLit = piece.tags.contains { $0 == tag || save?.tags.contains($0) == true }
                return isLit ? Pose(offset: CGSize(width: 0, height: -Tags.rowLift), turn: -piece.tilt, isLit: true) : Pose()
            }
            if let tag {
                return piece.tags.contains(tag)
                    ? Pose(offset: CGSize(width: 0, height: -Tags.lift), turn: -piece.tilt, isForward: true)
                    : Pose(offset: CGSize(width: 0, height: Tags.sink), wash: Tags.wash)
            }
            return piece.id == save?.id ? Pose(offset: CGSize(width: 0, height: -Tags.hover), turn: -piece.tilt, isForward: true) : Pose()
        }
    }

    /// Toward the pointer, further the nearer it is, straightening on the way.
    private static func drawnIn(_ piece: Piece, toward pointer: CGPoint?) -> Pose {
        guard let pointer else { return Pose() }
        let toward = CGVector(dx: pointer.x - piece.centre.x, dy: pointer.y - piece.centre.y)
        let distance = hypot(toward.dx, toward.dy)
        guard distance > 0, distance < Room.reach else { return Pose() }
        let nearness = 1 - distance / Room.reach
        let pull = min(nearness * nearness * Room.pull, distance * Room.hold)
        return Pose(
            offset: CGSize(width: toward.dx / distance * pull, height: toward.dy / distance * pull),
            turn: -piece.tilt * min(1, pull / Room.straight)
        )
    }
}

// MARK: - What each place shows

extension EmptyScene {
    /// The scene of every place but a Space, whose scene depends on the sheet. See `room(size:)`.
    @MainActor static func standard(_ kind: Kind) -> EmptyScene? {
        switch kind {
        case .pile: pile
        case .filed: filed
        case .favorites: favorites
        case .tags: tags
        case .trash: trash
        case .space: nil
        }
    }

    /// The pile, as `SavePile` lays it out. Each save is dealt in from below, leaning.
    @MainActor static let pile: EmptyScene = {
        var scene = Builder(size: SavePile.size)
        for card in SavePile.standard.cards {
            scene.add(card, x: card.foot.x, foot: card.foot.y, tilt: card.tilt, entry: Pose(offset: CGSize(width: 0, height: SavePile.drop), turn: card.dealTurn))
        }
        return scene.made(.pile)
    }()

    /// Three Spaces with their saves filed above their names: in each, the tallest save is in front
    /// and the ones behind show their top edge. They start as the loose pile Unsorted held.
    @MainActor static let filed: EmptyScene = {
        let saves = SavePile.standard
        let comment: StaticString = "A made-up Space, shown when Unsorted is empty"
        let spaces = [
            FiledSpace(.hauntedPalette, String(localized: "Posters", comment: comment), x: -270, saves: [
                Loose(.view, x: -96, foot: 150, turn: -7), Loose(.poster, x: -40, foot: 70, turn: 5),
            ]),
            FiledSpace(.hauntedCamera, String(localized: "Photographs", comment: comment), x: 0, saves: [
                Loose(.film, x: 84, foot: 138, turn: 6), Loose(.print, x: 40, foot: 58, turn: -4),
            ]),
            FiledSpace(.hauntedReading, String(localized: "Reading", comment: comment), x: 270, saves: [
                Loose(.note, x: -150, foot: 62, turn: -9), Loose(.quote, x: 150, foot: 74, turn: 8), Loose(.highlight, x: -4, foot: 40, turn: 3),
            ]),
        ]
        var scene = Builder(size: CGSize(width: 740, height: 344))
        for space in spaces {
            let top = Filed.floor + (space.saves.last.map { saves[$0.name].size.height } ?? 0)
            for (index, loose) in space.saves.enumerated() {
                let card = saves[loose.name]
                let foot = top + CGFloat(space.saves.count - 1 - index) * Filed.step - card.size.height
                scene.add(card, x: space.x, foot: foot, entry: Pose(offset: CGSize(width: loose.x - space.x, height: foot - loose.foot), turn: loose.turn))
            }
            scene.add(.space(space.icon, space.name, count: space.saves.count), size: Filed.label, x: space.x, foot: Filed.labelFoot)
        }
        return scene.made(.filed)
    }()

    /// A row of saves to choose from. Words are drawn over pictures, so none of them is cut short.
    @MainActor static let favorites: EmptyScene = {
        let saves = SavePile.standard
        let middle: CGFloat = 142
        var scene = Builder(size: CGSize(width: 872, height: 296))
        // Across, how far above the middle line, and the tilt.
        let row: [(SavePile.Name, CGFloat, CGFloat, CGFloat)] = [(.print, -340, 6, -5), (.poster, 0, 0, -2), (.film, 340, 4, -4), (.quote, -170, -10, 4), (.colour, 170, -12, 5)]
        for (name, x, up, tilt) in row {
            let card = saves[name]
            scene.add(card, x: x, foot: middle + up - card.size.height / 2, tilt: tilt, entry: Pose(offset: CGSize(width: 0, height: rise)))
        }
        return scene.made(.favorites)
    }()

    /// Six saves and the four tags they carry between them. Each tag's count is the saves that step forward for it.
    @MainActor static let tags: EmptyScene = {
        let saves = SavePile.standard
        let comment: StaticString = "A made-up tag, shown when there are no tags"
        let print = String(localized: "print", comment: comment), blue = String(localized: "blue", comment: comment)
        let motion = String(localized: "motion", comment: comment), type = String(localized: "type", comment: comment)
        let entry = Pose(offset: CGSize(width: 0, height: rise))
        var scene = Builder(size: CGSize(width: 800, height: 330))
        let cards: [(SavePile.Name, CGFloat, CGFloat, CGFloat, [String])] = [
            (.poster, -180, 64, 3, [print, motion, type]), (.print, 60, 66, 4, [print, blue]), (.film, -60, 100, -3, [motion]),
            (.view, 300, 96, 5, [print, blue]), (.highlight, -300, 84, -4, [type]), (.quote, 180, 104, -4, [type]),
        ]
        for (name, x, foot, tilt, tags) in cards {
            scene.add(saves[name], x: x, foot: foot, tilt: tilt, tags: tags, entry: entry)
        }
        let rows: [(String, CGFloat, CGFloat)] = [(print, -225, -2), (blue, -75, 1.5), (motion, 75, -1.5), (type, 225, 2)]
        for (tag, x, tilt) in rows {
            let count = cards.filter { $0.4.contains(tag) }.count
            scene.add(.tag(tag, count: count), size: Tags.row, x: x, foot: SomewhereSpacing.s1, tilt: tilt, tags: [tag], entry: entry)
        }
        return scene.made(.tags)
    }()

    /// Three sheets with nothing on them, because nothing is in the Trash.
    @MainActor static let trash: EmptyScene = {
        var scene = Builder(size: CGSize(width: 420, height: 262))
        let sheets: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [(232, -78, 8, -7), (121, 84, 34, 6), (104, -4, 2, 3)]
        for (height, x, foot, tilt) in sheets {
            scene.add(.sheet, size: CGSize(width: SavePile.cardWidth, height: height), x: x, foot: foot, tilt: tilt, entry: Pose(offset: CGSize(width: 0, height: rise)))
        }
        return scene.made(.trash)
    }()

    /// A Space's scene fills the sheet: its saves wait part way in at the two sides, and the middle
    /// is left empty for the title. `size` is the sheet, at the scene's own scale.
    @MainActor static func room(size: CGSize) -> EmptyScene {
        var scene = Builder(size: size)
        for save in waiting {
            scene.pieces.append(Piece(
                id: scene.pieces.count, content: save.content, size: save.size,
                centre: CGPoint(x: (save.isTrailing ? size.width : 0) + save.inset, y: size.height * save.down),
                tilt: save.tilt, entry: Pose(offset: CGSize(width: save.isTrailing ? Room.outside : -Room.outside, height: 0))
            ))
        }
        return scene.made(.space)
    }

    /// The saves at a Space's edges: pictures and colours only, since words would be cut short.
    @MainActor private static let waiting: [Waiting] = {
        let saves = SavePile.standard
        let ochre = "#C28F2C"
        func waiting(_ name: SavePile.Name, trailing: Bool = false, inset: CGFloat, down: CGFloat, tilt: CGFloat) -> Waiting {
            Waiting(content: .save(saves[name].item, saves[name].picture), size: saves[name].size, isTrailing: trailing, inset: inset, down: down, tilt: tilt)
        }
        return [
            waiting(.colour, inset: -4, down: 0.1, tilt: -8),
            waiting(.poster, inset: 18, down: 0.48, tilt: 5),
            waiting(.view, inset: 36, down: 0.9, tilt: -4),
            waiting(.film, trailing: true, inset: -30, down: 0.14, tilt: 6),
            waiting(.print, trailing: true, inset: -12, down: 0.56, tilt: -5),
            Waiting(
                content: .save(Item(type: .colour, text: ochre, palette: [ochre]), nil), size: saves[.colour].size,
                isTrailing: true, inset: -36, down: 0.9, tilt: 4
            ),
        ]
    }()

    private struct Waiting {
        let content: Piece.Content
        let size: CGSize
        /// At the right edge of the sheet, not the left.
        let isTrailing: Bool
        /// Its middle, from that edge.
        let inset: CGFloat
        /// Its middle, as a share of the sheet's height.
        let down: CGFloat
        let tilt: CGFloat
    }

    private struct FiledSpace {
        let icon: SomewhereIconName
        let name: String
        let x: CGFloat
        /// From the back.
        let saves: [Loose]

        init(_ icon: SomewhereIconName, _ name: String, x: CGFloat, saves: [Loose]) {
            (self.icon, self.name, self.x, self.saves) = (icon, name, x, saves)
        }
    }

    /// Where a save lay in the loose pile, before it was filed.
    private struct Loose {
        let name: SavePile.Name
        let x: CGFloat
        let foot: CGFloat
        let turn: CGFloat

        init(_ name: SavePile.Name, x: CGFloat, foot: CGFloat, turn: CGFloat) {
            (self.name, self.x, self.foot, self.turn) = (name, x, foot, turn)
        }
    }

    /// Places pieces the way the designs give them: right of the scene's middle, and up from its floor.
    private struct Builder {
        let size: CGSize
        var pieces: [Piece] = []

        mutating func add(_ content: Piece.Content, size piece: CGSize, x: CGFloat, foot: CGFloat, tilt: CGFloat = 0, tags: [String] = [], entry: Pose = Pose()) {
            pieces.append(Piece(
                id: pieces.count, content: content, size: piece,
                centre: CGPoint(x: size.width / 2 + x, y: size.height - foot - piece.height / 2),
                tilt: tilt, tags: tags, entry: entry
            ))
        }

        mutating func add(_ card: SavePile.Card, x: CGFloat, foot: CGFloat, tilt: CGFloat = 0, tags: [String] = [], entry: Pose = Pose()) {
            add(.save(card.item, card.picture), size: card.size, x: x, foot: foot, tilt: tilt, tags: tags, entry: entry)
        }

        func made(_ kind: Kind) -> EmptyScene { EmptyScene(kind: kind, size: size, pieces: pieces) }
    }
}
