import AppKit
import SwiftUI

/// The icons the app uses, from two sets. Origami is our own: it marks the places, Spaces and pages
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

    case origamiAllSaves = "origami-all-saves"
    case origamiBookmark = "origami-bookmark"
    case origamiBriefcase = "origami-briefcase"
    case origamiBrush = "origami-brush"
    case origamiCalligraphy = "origami-calligraphy"
    case origamiCamera = "origami-camera"
    case origamiCar = "origami-car"
    case origamiCloud = "origami-cloud"
    case origamiEmptyBox = "origami-empty-box"
    case origamiFavorites = "origami-favorites"
    case origamiFilm = "origami-film"
    case origamiFolder = "origami-folder"
    case origamiGame = "origami-game"
    case origamiGift = "origami-gift"
    case origamiGraduation = "origami-graduation"
    case origamiHammer = "origami-hammer"
    case origamiHeart = "origami-heart"
    case origamiHome = "origami-home"
    case origamiIdeas = "origami-ideas"
    case origamiInformation = "origami-information"
    case origamiKitchen = "origami-kitchen"
    case origamiLeaf = "origami-leaf"
    case origamiLightning = "origami-lightning"
    case origamiMap = "origami-map"
    case origamiMusic = "origami-music"
    case origamiNews = "origami-news"
    case origamiPalette = "origami-palette"
    case origamiPaw = "origami-paw"
    case origamiPencil = "origami-pencil"
    case origamiPeople = "origami-people"
    case origamiPicture = "origami-picture"
    case origamiQuotes = "origami-quotes"
    case origamiReading = "origami-reading"
    case origamiSettings = "origami-settings"
    case origamiShopping = "origami-shopping"
    case origamiSparkles = "origami-sparkles"
    case origamiTags = "origami-tags"
    case origamiTeacup = "origami-teacup"
    case origamiTrash = "origami-trash"
    case origamiTravel = "origami-travel"
    case origamiType = "origami-type"
    case origamiUnsorted = "origami-unsorted"
    case origamiWave = "origami-wave"

    var isOrigami: Bool { rawValue.hasPrefix("origami-") }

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
