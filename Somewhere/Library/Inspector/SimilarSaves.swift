import Foundation
import UniformTypeIdentifiers

/// What the chips above the similar saves filter by.
enum SimilarKind: CaseIterable, Hashable, Sendable {
    case images, videos, text

    /// A link or post counts as a picture when it shows one, and as words when it doesn't.
    init(_ item: Item, hasPicture: Bool) {
        switch item.type {
        case .video, .gif: self = .videos
        case .image, .screenshot, .pdf, .colour: self = .images
        case .quote, .note: self = .text
        case .post where Self.isFilm(item.originalFilename): self = .videos
        case .link, .post: self = hasPicture ? .images : .text
        }
    }

    var title: String {
        switch self {
        case .images: String(localized: "Images")
        case .videos: String(localized: "Videos")
        case .text: String(localized: "Text")
        }
    }

    private static func isFilm(_ filename: String?) -> Bool {
        guard let ext = filename.map({ ($0 as NSString).pathExtension }), !ext.isEmpty else { return false }
        return UTType(filenameExtension: ext)?.conforms(to: .movie) == true
    }
}

/// How alike two saves are, 1 being the same.
struct Likeness: Equatable, Sendable {
    /// What they are about.
    var subject = 0.0
    /// How their pictures look, when both have one.
    var look: Double?
}

/// Finds the saves most like one save, from what is known about each: what it is about, how it looks,
/// its tags, the site it came from, its colours and the Spaces it is in.
enum SimilarSaves {
    /// "Similar saves" in Settings.
    static let settingKey = "SimilarSaves"

    /// Below this, two saves only share something weak, such as one Space or their type.
    static let threshold = 2.0
    static let limit = 60

    // What each thing in common is worth.
    static let sharedTag = 3.0
    static let sameSite = 2.0
    static let closeColour = 1.5
    static let sharedSpace = 1.0
    static let sameType = 0.5
    /// Times how much closer they are than unrelated saves often come.
    static let likeness = 12.0
    static let unrelated = (subject: 0.33, look: 0.55)
    /// Two colours closer than this look like the same colour.
    static let colourDistance = 0.08
    /// Only the main colours count: a small accent shared by two pictures doesn't make them alike.
    static let coloursCompared = 3

    /// The saves like `item`, most alike first; equally alike, newest first.
    static func rank(_ item: Item, among items: [Item], likeness: [UUID: Likeness] = [:]) -> [Item] {
        let target = Features(item)
        var scored: [(item: Item, score: Double)] = []
        for other in items where other.id != item.id && !other.isTrashed {
            let score = target.score(against: Features(other), likeness: likeness[other.id] ?? Likeness())
            if score >= threshold { scored.append((other, score)) }
        }
        scored.sort { $0.score == $1.score ? Item.newestFirst($0.item, $1.item) : $0.score > $1.score }
        return scored.prefix(limit).map(\.item)
    }

    /// One save, read once into what is compared.
    private struct Features {
        let type: ItemType
        let tags: Set<String>
        let site: String?
        let colours: [LabColour]
        let spaces: Set<UUID>

        init(_ item: Item) {
            type = item.type
            tags = Set(item.tags.map(Self.key))
            site = item.source.site
            colours = item.palette.prefix(SimilarSaves.coloursCompared).compactMap(LabColour.init(hex:))
            spaces = Set(item.spaceIDs)
        }

        func score(against other: Features, likeness: Likeness) -> Double {
            var score = Double(tags.intersection(other.tags).count) * SimilarSaves.sharedTag
            if let site, site == other.site { score += SimilarSaves.sameSite }
            if let look = likeness.look {
                // Two pictures are compared by how they look, which says more than their colours. What they
                // are about is often no more than "outdoor" and "sky", which most photos share.
                score += max(look - SimilarSaves.unrelated.look, 0) * SimilarSaves.likeness
            } else {
                let close = colours.filter { colour in other.colours.contains { $0.distance(to: colour) < SimilarSaves.colourDistance } }
                score += Double(min(close.count, 2)) * SimilarSaves.closeColour
                score += max(likeness.subject - SimilarSaves.unrelated.subject, 0) * SimilarSaves.likeness
            }
            score += Double(min(spaces.intersection(other.spaces).count, 1)) * SimilarSaves.sharedSpace
            if type == other.type { score += SimilarSaves.sameType }
            return score
        }

        /// Tags match whatever their case or accents, as tags do everywhere else.
        private static func key(_ text: String) -> String {
            text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        }
    }
}
