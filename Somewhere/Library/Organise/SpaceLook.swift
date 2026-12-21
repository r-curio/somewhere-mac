/// A Space's colour. Saved by name, so each theme can draw its own shade. There is no red,
/// which belongs to Wisp's bookmark.
enum SpaceColour: String, CaseIterable, Sendable {
    case orange, yellow, green, teal, blue, purple, pink, grey

    var name: String {
        switch self {
        case .orange: String(localized: "Orange")
        case .yellow: String(localized: "Yellow")
        case .green: String(localized: "Green")
        case .teal: String(localized: "Teal")
        case .blue: String(localized: "Blue")
        case .purple: String(localized: "Purple")
        case .pink: String(localized: "Pink")
        case .grey: String(localized: "Grey")
        }
    }
}

/// An icon a Space can wear, and the words that find it.
struct SpaceIcon: Identifiable, Sendable {
    let icon: SomewhereIconName
    /// What a Space's file calls it. Most are the MingCute names Somewhere first used, so never change
    /// one: Spaces that have it would go back to a folder.
    let savedName: String
    let name: String
    let keywords: String

    var id: SomewhereIconName { icon }

    static let standard = SomewhereIconName.hauntedFolder

    private init(_ icon: SomewhereIconName, _ savedName: String, _ name: String, _ keywords: String) {
        self.icon = icon
        self.savedName = savedName
        self.name = name
        self.keywords = keywords
    }

    static let all = [
        SpaceIcon(.hauntedFolder, "folder-fill", String(localized: "Folder"), String(localized: "files project")),
        SpaceIcon(.hauntedFavorites, "star-fill", String(localized: "Star"), String(localized: "favorite best")),
        SpaceIcon(.hauntedHeart, "heart-fill", String(localized: "Heart"), String(localized: "love like health")),
        SpaceIcon(.hauntedBookmark, "bookmark-fill", String(localized: "Bookmark"), String(localized: "read later save")),
        SpaceIcon(.hauntedTags, "tag-fill", String(localized: "Tag"), String(localized: "label price")),
        SpaceIcon(.hauntedSparkles, "sparkles-2-fill", String(localized: "Sparkles"), String(localized: "magic new AI")),
        SpaceIcon(.hauntedLightning, "lightning-fill", String(localized: "Lightning"), String(localized: "fast energy power")),
        SpaceIcon(.hauntedPalette, "palette-fill", String(localized: "Palette"), String(localized: "design art colour color")),
        SpaceIcon(.hauntedBrush, "brush-2-fill", String(localized: "Brush"), String(localized: "paint design art")),
        SpaceIcon(.hauntedCalligraphy, "calligraphy", String(localized: "Pen nib"), String(localized: "ink calligraphy writing lettering")),
        SpaceIcon(.hauntedPencil, "pencil-fill", String(localized: "Pencil"), String(localized: "write draw edit")),
        SpaceIcon(.hauntedType, "font-size-fill", String(localized: "Letters"), String(localized: "type typography font text")),
        SpaceIcon(.hauntedEmptyBox, "empty-box-fill", String(localized: "Box"), String(localized: "empty package archive")),
        SpaceIcon(.hauntedPicture, "pic-fill", String(localized: "Picture"), String(localized: "image photo")),
        SpaceIcon(.hauntedCamera, "camera-2-fill", String(localized: "Camera"), String(localized: "photo photography")),
        SpaceIcon(.hauntedQuotes, "quote-left-fill", String(localized: "Quote"), String(localized: "words saying")),
        SpaceIcon(.hauntedReading, "book-6-fill", String(localized: "Book"), String(localized: "read reading")),
        SpaceIcon(.hauntedNews, "news-fill", String(localized: "News"), String(localized: "article newspaper")),
        SpaceIcon(.hauntedIdeas, "bulb-fill", String(localized: "Bulb"), String(localized: "idea light")),
        SpaceIcon(.hauntedGraduation, "mortarboard-fill", String(localized: "Graduation cap"), String(localized: "school study learn course")),
        SpaceIcon(.hauntedBriefcase, "briefcase-fill", String(localized: "Briefcase"), String(localized: "work job business")),
        SpaceIcon(.hauntedHammer, "hammer-fill", String(localized: "Hammer"), String(localized: "build tool make")),
        SpaceIcon(.hauntedHome, "home-3-fill", String(localized: "Home"), String(localized: "house interior")),
        SpaceIcon(.hauntedKitchen, "fork-knife-fill", String(localized: "Cooking pot"), String(localized: "fork and knife food recipe kitchen restaurant cook")),
        SpaceIcon(.hauntedTeacup, "teacup-fill", String(localized: "Teacup"), String(localized: "coffee drink cafe")),
        SpaceIcon(.hauntedLeaf, "leaf-fill", String(localized: "Leaf"), String(localized: "plant garden nature")),
        SpaceIcon(.hauntedPaw, "paw-fill", String(localized: "Paw"), String(localized: "pet animal dog cat")),
        SpaceIcon(.hauntedShopping, "shopping-cart-1-fill", String(localized: "Shopping bag"), String(localized: "cart buy shop wishlist")),
        SpaceIcon(.hauntedGift, "gift-fill", String(localized: "Gift"), String(localized: "present birthday")),
        SpaceIcon(.hauntedTravel, "airplane-fill", String(localized: "Suitcase"), String(localized: "airplane travel trip flight luggage")),
        SpaceIcon(.hauntedMap, "map-fill", String(localized: "Map"), String(localized: "travel place")),
        SpaceIcon(.hauntedCar, "car-fill", String(localized: "Car"), String(localized: "drive vehicle")),
        SpaceIcon(.hauntedFilm, "film-fill", String(localized: "Film"), String(localized: "movie video cinema")),
        SpaceIcon(.hauntedMusic, "music-2-fill", String(localized: "Music"), String(localized: "song sound")),
        SpaceIcon(.hauntedGame, "game-2-fill", String(localized: "Game"), String(localized: "play controller")),
        SpaceIcon(.hauntedPeople, "group-fill", String(localized: "People"), String(localized: "group team family")),
        SpaceIcon(.hauntedWave, "wave", String(localized: "Waving hand"), String(localized: "hello hi welcome personal")),
    ]

    static func matching(_ text: String) -> [SpaceIcon] {
        let words = text.split(separator: " ")
        return all.filter { icon in
            let known = "\(icon.name) \(icon.keywords)".split(separator: " ")
            return words.allSatisfy { word in known.contains { $0.range(of: word, options: [.anchored, .caseInsensitive, .diacriticInsensitive]) != nil } }
        }
    }
}

extension Space {
    /// The icon to draw: the one chosen, or a folder for none or one this version doesn't know.
    var shownIcon: SomewhereIconName {
        SpaceIcon.all.first { $0.savedName == icon }?.icon ?? SpaceIcon.standard
    }

    var shownColour: SpaceColour? { colour.flatMap(SpaceColour.init) }
}
