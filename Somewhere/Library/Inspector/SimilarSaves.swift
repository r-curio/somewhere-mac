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

    /// What it is worth to be this close in what two saves are about.
    static func worth(ofSubject closeness: Double) -> Double { max(closeness - unrelated.subject, 0) * likeness }
    /// What it is worth to look this alike.
    static func worth(ofLook closeness: Double) -> Double { max(closeness - unrelated.look, 0) * likeness }

    /// One save, read once into what is compared.
    private struct Features {
        let type: ItemType
        let tagsAndSite: TagsAndSite
        let colours: [LabColour]
        let spaces: Set<UUID>

        init(_ item: Item) {
            type = item.type
            tagsAndSite = TagsAndSite(item)
            colours = item.palette.prefix(SimilarSaves.coloursCompared).compactMap(LabColour.init(hex:))
            spaces = Set(item.spaceIDs)
        }

        func score(against other: Features, likeness: Likeness) -> Double {
            var score = tagsAndSite.worth(of: other.tagsAndSite)
            if let look = likeness.look {
                // Two pictures are compared by how they look, which says more than their colours. What they
                // are about is often no more than "outdoor" and "sky", which most photos share.
                score += SimilarSaves.worth(ofLook: look)
            } else {
                let close = colours.filter { colour in other.colours.contains { $0.distance(to: colour) < SimilarSaves.colourDistance } }
                score += Double(min(close.count, 2)) * SimilarSaves.closeColour
                score += SimilarSaves.worth(ofSubject: likeness.subject)
            }
            score += Double(min(spaces.intersection(other.spaces).count, 1)) * SimilarSaves.sharedSpace
            if type == other.type { score += SimilarSaves.sameType }
            return score
        }
    }
}

/// What a save says of itself, read once to compare with others.
struct TagsAndSite: Sendable {
    let tags: Set<String>
    let site: String?

    init(_ item: Item) {
        tags = Set(item.tags.map(Tags.key))
        site = item.source.site
    }

    /// What having these in common is worth.
    func worth(of other: TagsAndSite) -> Double {
        Double(tags.intersection(other.tags).count) * SimilarSaves.sharedTag + (site != nil && site == other.site ? SimilarSaves.sameSite : 0)
    }
}
