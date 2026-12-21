import CoreGraphics
import Foundation

/// The saves heaped above the empty library's title: one of each kind Somewhere keeps, so a new
/// library shows what it is for before there is anything in it. Laid out as in
/// `design/empty-states/all-saves-push-around.html`.
///
/// Pictures stand high at the back and words low in front, so pushing one aside shows what is
/// under it. Every size here is at full scale; the view draws the whole pile smaller when it must.
struct SavePile {
    struct Card: Identifiable {
        /// Its place in the pile, from the back. Cards are dealt in this order.
        let id: Int
        let item: Item
        let picture: CardPicture?
        let size: CGSize
        /// The middle of its bottom edge: right of the pile's middle, and up from the pile's floor.
        let foot: CGPoint
        /// Degrees clockwise, at rest.
        let tilt: CGFloat

        /// Its middle, from the pile's top left.
        var centre: CGPoint {
            CGPoint(x: SavePile.size.width / 2 + foot.x, y: SavePile.size.height - foot.y - size.height / 2)
        }

        /// The lean it is dealt in with, one way then the other.
        var dealTurn: CGFloat { id.isMultiple(of: 2) ? -SavePile.dealTurn : SavePile.dealTurn }
    }

    /// How far the pointer has moved a card, and turned it.
    struct Push: Equatable {
        var offset = CGSize.zero
        var turn: CGFloat = 0
    }

    static let cardWidth = SomewhereSpacing.s9 * 2 + SomewhereSpacing.s4
    /// The room the pile takes at rest.
    static let size = CGSize(width: 800, height: 356)
    /// The folder in the bundle holding the pictures. See `design/empty-states/pictures` for where they are from.
    static let pictures = "FirstSave"

    /// The pointer moves cards whose middle is nearer than this, and the nearest by this much.
    static let reach: CGFloat = 230
    static let force: CGFloat = 120
    /// Degrees turned for each point pushed sideways.
    static let turn: CGFloat = 0.1
    /// Cards give way freely sideways and upwards, and only this much downwards, onto the title.
    static let sink: CGFloat = 0.3
    /// Where a card waits before it is dealt in: this far below its place, leaning this much.
    static let drop: CGFloat = 110
    static let dealTurn: CGFloat = 9

    @MainActor static let standard = SavePile()

    /// The saves by name, in the order the pile holds them. The other empty places borrow them.
    enum Name: Int {
        case poster, film, print, view, note, quote, colour, highlight
    }

    let cards: [Card]

    subscript(name: Name) -> Card { cards[name.rawValue] }

    @MainActor init() {
        let note = String(localized: "Try warm paper with cold ink for the cover", comment: "A made-up note, shown in an empty library")
        let quote = String(localized: "“Less, but better”\n— Dieter Rams", comment: "A quote and who said it, shown in an empty library")
        let highlight = String(localized: "White space is to be regarded as an active element", comment: "Words marked in a book, shown in an empty library")
        let book = String(localized: "The New Typography", comment: "The book the marked words are from")
        let colour = "#2F5D50"

        // The back row, then the front.
        let saves = [
            Save(Item(type: .image, palette: ["#1B2447"]), Self.picture("may-milton", width: 352, height: 464), x: -222, y: 104, tilt: 5),
            Save(Item(type: .video, palette: ["#4A4744"]), Self.picture("dread-trotting", width: 352, height: 264), x: -44, y: 168, tilt: -4),
            Save(Item(type: .image, palette: ["#6F93BF"]), Self.picture("scolopendrium", width: 352, height: 452), x: 128, y: 112, tilt: 6),
            Save(Item(type: .image, palette: ["#9DB3C4"]), Self.picture("south-wind-clear-sky", width: 352, height: 242), x: 306, y: 170, tilt: -7),
            Save(Item(type: .note, text: note), x: -304, y: 10, tilt: -6),
            Save(Item(type: .quote, text: quote), x: -134, y: 26, tilt: 4),
            Save(Item(type: .colour, text: colour, palette: [colour]), x: 36, y: 8, tilt: -3),
            Save(Item(type: .quote, title: book, text: highlight), x: 206, y: 18, tilt: 5),
        ]
        cards = saves.enumerated().map { index, save in
            let content = CardContent(item: save.item, aspectRatio: save.picture?.aspectRatio)
            let height = CardSizing.height(of: content, width: Self.cardWidth)
            return Card(
                id: index, item: save.item, picture: save.picture, size: CGSize(width: Self.cardWidth, height: height),
                foot: CGPoint(x: save.x, y: save.y), tilt: save.tilt
            )
        }
    }

    private struct Save {
        let item: Item
        let picture: CardPicture?
        let x: CGFloat
        let y: CGFloat
        let tilt: CGFloat

        init(_ item: Item, _ picture: CardPicture? = nil, x: CGFloat, y: CGFloat, tilt: CGFloat) {
            (self.item, self.picture, self.x, self.y, self.tilt) = (item, picture, x, y, tilt)
        }
    }

    private static func picture(_ name: String, width: CGFloat, height: CGFloat) -> CardPicture? {
        Bundle.main.url(forResource: name, withExtension: "jpg", subdirectory: pictures)
            .map { CardPicture(url: $0, aspectRatio: width / height) }
    }

    /// Where the pointer pushes a card: straight away from itself, harder the nearer it is.
    /// `pointer` is measured like `Card.centre`, from the pile's top left at full scale.
    static func push(on card: Card, from pointer: CGPoint?) -> Push {
        push(at: card.centre, from: pointer, reach: reach, force: force, turn: turn, sink: sink)
    }

    /// The same push on anything with a middle, as hard and as far as asked.
    static func push(at centre: CGPoint, from pointer: CGPoint?, reach: CGFloat, force: CGFloat, turn: CGFloat, sink: CGFloat) -> Push {
        guard let pointer else { return Push() }
        let away = CGVector(dx: centre.x - pointer.x, dy: centre.y - pointer.y)
        let distance = hypot(away.dx, away.dy)
        // A pointer on the very middle has no way to push.
        guard distance > 0, distance < reach else { return Push() }
        let strength = (1 - distance / reach) * force / distance
        let across = away.dx * strength
        return Push(offset: CGSize(width: across, height: away.dy * strength * (away.dy > 0 ? sink : 1)), turn: across * turn)
    }
}
