import Foundation

/// What kind of thing an item is. Stored as its raw value in the sidecar.
enum ItemType: String, Codable, CaseIterable, Sendable {
    case image
    case screenshot
    case gif
    case video
    case pdf
    case link
    case quote
    case note
    /// A swatch. Its hex code, such as "#A4502B", is its text and its palette.
    case colour
    /// A post from a social site: its author is the title and its words the text, with its photos or
    /// video as the original and the extra files.
    case post
}

/// Who posted a post, where and when.
struct PostDetails: Codable, Hashable, Sendable {
    /// The site, such as "Bluesky".
    var site: String
    /// Such as "@jane.bsky.social".
    var handle: String?
    var postedAt: Date?
}

/// Where an item was captured from.
struct ItemSource: Codable, Hashable, Sendable {
    /// Display name of the app it came from, e.g. "Safari".
    var appName: String?
    /// Bundle identifier of that app, e.g. "com.apple.Safari".
    var bundleID: String?
    /// The page or file it came from. For a link item, this is the link.
    var url: URL?

    init(appName: String? = nil, bundleID: String? = nil, url: URL? = nil) {
        self.appName = appName
        self.bundleID = bundleID
        self.url = url
    }
}

/// What on-device (or bring-your-own-key) AI learned about an item.
///
/// AI writes titles and tags straight into `Item.title` and `Item.tags`, where the
/// user can edit them. This holds the rest: what search uses, and what AI did by itself.
struct ItemAI: Codable, Hashable, Sendable {
    /// What the picture shows, used by search. See `LookBackfill`.
    var imageLabels: [String]
    /// Text found inside the picture (OCR), used by search. Empty when it was read and has none,
    /// `nil` when it hasn't been read. See `TextBackfill`.
    var ocrText: String?
    /// The Space AI filed it in by itself. Stays when it goes back to Unsorted, so that Space isn't tried again.
    /// See `AutomaticSorting`.
    var sortedInto: UUID?
    /// When AI wrote the title and tags, or found the item needed none. `nil` means it hasn't. See `TitlesAndTags`.
    var processedAt: Date?

    init(imageLabels: [String] = [], ocrText: String? = nil, processedAt: Date? = nil) {
        self.imageLabels = imageLabels
        self.ocrText = ocrText
        self.processedAt = processedAt
    }
}

/// One saved thing in the library. On disk it is `Items/<id>/item.json`; see `docs/library-format.md`.
struct Item: Codable, Hashable, Identifiable, Sendable {
    var id: UUID
    var type: ItemType
    var title: String
    /// The words of a quote or note. `nil` for other types.
    var text: String?
    /// The user's own words about the item, on any type.
    var note: String?
    /// What it says in a sentence or two, written by AI and editable by hand. Empty when there was too little
    /// to say or it was taken away, `nil` when it hasn't been written. See `Summaries`.
    var summary: String?
    var tags: [String]
    /// The Spaces this item is in. Membership lives here, not in the Space,
    /// so editing one item never writes a file another item shares.
    var spaceIDs: [UUID]
    /// True until the item is sorted out of the Inbox.
    var inInbox: Bool
    var isFavorite: Bool
    /// When it was moved to the Trash. `nil` for everything else. The rest of the item stays as
    /// it was, so putting it back is only a matter of clearing this.
    var deletedAt: Date?
    /// Main colours as `#RRGGBB` hex strings, most dominant first.
    var palette: [String]
    var source: ItemSource
    /// What a link's page says it is: a product, book, film or recipe. `nil` for everything else.
    var details: LinkDetails?
    /// For a post.
    var post: PostDetails?
    /// Files after the original, such as a post's other photos: `extra-1.jpg`, `extra-2.png` and so on,
    /// in order. Written once with the item, like the original. `nil` when there are none.
    var extraFilenames: [String]?
    /// File name of the original inside the item's folder, e.g. `original.png`.
    /// Set by `LibraryStore` when the item is created and never changed after.
    var originalFilename: String?
    var createdAt: Date
    var modifiedAt: Date
    var ai: ItemAI

    init(
        id: UUID = UUID(),
        type: ItemType,
        title: String = "",
        text: String? = nil,
        note: String? = nil,
        tags: [String] = [],
        spaceIDs: [UUID] = [],
        inInbox: Bool = true,
        isFavorite: Bool = false,
        deletedAt: Date? = nil,
        palette: [String] = [],
        source: ItemSource = ItemSource(),
        createdAt: Date = .now,
        modifiedAt: Date? = nil,
        ai: ItemAI = ItemAI()
    ) {
        self.id = id
        self.type = type
        self.title = title
        self.text = text
        self.note = note
        self.tags = tags
        self.spaceIDs = spaceIDs
        self.inInbox = inInbox
        self.isFavorite = isFavorite
        self.deletedAt = deletedAt?.wholeSeconds
        self.palette = palette
        self.source = source
        self.originalFilename = nil
        self.createdAt = createdAt.wholeSeconds
        self.modifiedAt = (modifiedAt ?? createdAt).wholeSeconds
        self.ai = ai
    }

    var isTrashed: Bool { deletedAt != nil }
    /// Counted in Unsorted. Nothing in the Trash is waiting to be sorted.
    var isUnsorted: Bool { inInbox && !isTrashed }

    static func newestFirst(_ lhs: Item, _ rhs: Item) -> Bool {
        (lhs.createdAt, lhs.id.uuidString) > (rhs.createdAt, rhs.id.uuidString)
    }

    /// The order in the Trash.
    static func lastDeletedFirst(_ lhs: Item, _ rhs: Item) -> Bool {
        let (left, right) = (lhs.deletedAt ?? .distantPast, rhs.deletedAt ?? .distantPast)
        return left == right ? newestFirst(lhs, rhs) : left > right
    }
}

/// A project or mood board. On disk it is `Spaces/<id>.json`, one file per Space.
struct Space: Codable, Hashable, Identifiable, Sendable {
    var id: UUID
    var name: String
    /// Where the Space sits among its siblings, lowest first. A fraction between its neighbours,
    /// so moving one Space rewrites only its own file. `nil` until Spaces are first ordered.
    var position: Double?
    /// The Space this one is inside. See `SpaceTree` for what counts as nested.
    var parentID: UUID?
    /// The saved name of its icon, such as "palette-fill" (see `SpaceIcon`). `nil` is the folder. A plain string,
    /// so an icon added by a newer Somewhere is kept even where it can't be drawn.
    var icon: String?
    /// The name of its colour, such as "orange". A plain string for the same reason.
    var colour: String?
    var createdAt: Date
    var modifiedAt: Date

    init(id: UUID = UUID(), name: String, position: Double? = nil, parentID: UUID? = nil, icon: String? = nil, colour: String? = nil, createdAt: Date = .now, modifiedAt: Date? = nil) {
        self.id = id
        self.name = name
        self.position = position
        self.parentID = parentID
        self.icon = icon
        self.colour = colour
        self.createdAt = createdAt.wholeSeconds
        self.modifiedAt = (modifiedAt ?? createdAt).wholeSeconds
    }
}

extension Date {
    /// Sidecars store dates as ISO 8601 to the second, so dates are kept to whole
    /// seconds in memory too. That way a value read back equals the value written.
    var wholeSeconds: Date {
        Date(timeIntervalSince1970: timeIntervalSince1970.rounded(.down))
    }
}
