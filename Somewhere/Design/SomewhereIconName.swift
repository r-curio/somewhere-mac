import AppKit
import SwiftUI

/// The icons the app uses, from two sets. Haunted is our own: it marks the places, Spaces and pages
/// in a sidebar, and is drawn by `design/sidebar-icons/draw.js`. MingCute is for everything else
/// (Apache 2.0, licence in Resources/Licences). The raw value is the name in the asset catalog,
/// which for MingCute is also its name there.
enum SomewhereIconName: String, CaseIterable, Sendable {
    case addLine = "add-line"
    case arrowDownLine = "arrow-down-line"
    case arrowUpLine = "arrow-up-line"
    case back2Line = "back-2-line"
    case camera2Line = "camera-2-line"
    case checkLine = "check-line"
    case closeCircleFill = "close-circle-fill"
    case closeLine = "close-line"
    case columns3Line = "columns-3-line"
    case computerLine = "computer-line"
    case copy2Line = "copy-2-line"
    case delete2Line = "delete-2-line"
    case documentLine = "document-line"
    case downLine = "down-line"
    case eyedropperLine = "eyedropper-line"
    case externalLinkLine = "external-link-line"
    case filmLine = "film-line"
    case filter2Line = "filter-2-line"
    case folderLine = "folder-line"
    case fullscreenLine = "fullscreen-line"
    case gridLine = "grid-line"
    case hashtagLine = "hashtag-line"
    case inboxLine = "inbox-line"
    case keyboardLine = "keyboard-line"
    case layout4Line = "layout-4-line"
    case layoutGridLine = "layout-grid-line"
    case leftLine = "left-line"
    case linkLine = "link-line"
    case listCheckLine = "list-check-line"
    case more1Line = "more-1-line"
    case palette2Line = "palette-2-line"
    case picLine = "pic-line"
    case playFill = "play-fill"
    case plugin2Line = "plugin-2-line"
    case quoteLeftLine = "quote-left-line"
    case rectangleLine = "rectangle-line"
    case rectangleVerticalLine = "rectangle-vertical-line"
    case refresh1Line = "refresh-1-line"
    case rightLine = "right-line"
    case scanLine = "scan-line"
    case screenshotLine = "screenshot-line"
    case search2Line = "search-2-line"
    case settings3Line = "settings-3-line"
    case sidebarLeftLine = "sidebar-left-line"
    case sortDescendingLine = "sort-descending-line"
    case sparklesLine = "sparkles-line"
    case squareLine = "square-line"
    case starFill = "star-fill"
    case starLine = "star-line"
    case textLine = "text-line"
    case timeLine = "time-line"
    case videoLine = "video-line"
    case pdfLine = "pdf-line"
    case shoppingBag1Line = "shopping-bag-1-line"
    case book2Line = "book-2-line"
    case forkSpoonLine = "fork-spoon-line"
    case chat3Line = "chat-3-line"
    case world2Line = "world-2-line"

    case hauntedAllSaves = "haunted-all-saves"
    case hauntedBookmark = "haunted-bookmark"
    case hauntedBriefcase = "haunted-briefcase"
    case hauntedBrush = "haunted-brush"
    case hauntedCalligraphy = "haunted-calligraphy"
    case hauntedCamera = "haunted-camera"
    case hauntedCar = "haunted-car"
    case hauntedCloud = "haunted-cloud"
    case hauntedEmptyBox = "haunted-empty-box"
    case hauntedFavorites = "haunted-favorites"
    case hauntedFilm = "haunted-film"
    case hauntedFolder = "haunted-folder"
    case hauntedGame = "haunted-game"
    case hauntedGift = "haunted-gift"
    case hauntedGraduation = "haunted-graduation"
    case hauntedHammer = "haunted-hammer"
    case hauntedHeart = "haunted-heart"
    case hauntedHome = "haunted-home"
    case hauntedIdeas = "haunted-ideas"
    case hauntedInformation = "haunted-information"
    case hauntedKitchen = "haunted-kitchen"
    case hauntedLeaf = "haunted-leaf"
    case hauntedLightning = "haunted-lightning"
    case hauntedMap = "haunted-map"
    case hauntedMusic = "haunted-music"
    case hauntedNews = "haunted-news"
    case hauntedPalette = "haunted-palette"
    case hauntedPaw = "haunted-paw"
    case hauntedPencil = "haunted-pencil"
    case hauntedPeople = "haunted-people"
    case hauntedPicture = "haunted-picture"
    case hauntedQuotes = "haunted-quotes"
    case hauntedReading = "haunted-reading"
    case hauntedSettings = "haunted-settings"
    case hauntedShopping = "haunted-shopping"
    case hauntedSparkles = "haunted-sparkles"
    case hauntedTags = "haunted-tags"
    case hauntedTeacup = "haunted-teacup"
    case hauntedTrash = "haunted-trash"
    case hauntedTravel = "haunted-travel"
    case hauntedType = "haunted-type"
    case hauntedUnsorted = "haunted-unsorted"
    case hauntedWave = "haunted-wave"

    var isHaunted: Bool { rawValue.hasPrefix("haunted-") }

    var image: Image { Image(rawValue) }

    /// Drawn at the size macOS uses for icons in menus.
    var menuImage: Image {
        guard let image = NSImage(named: rawValue)?.copy() as? NSImage else { return self.image }
        image.size = NSSize(width: SomewhereIconSize.small + SomewhereSpacing.s1, height: SomewhereIconSize.small + SomewhereSpacing.s1)
        image.isTemplate = true
        return Image(nsImage: image)
    }
}

extension Label where Title == Text, Icon == Image {
    /// A menu item or button title with an icon.
    init(_ title: String, icon: SomewhereIconName) {
        self.init { Text(title) } icon: { icon.menuImage }
    }

    init(_ title: LocalizedStringKey, icon: SomewhereIconName) {
        self.init { Text(title) } icon: { icon.menuImage }
    }
}
