import AppKit

/// Sizes used by the library window. Every value is built from the design tokens.
enum LibraryMetrics {
    /// The window colour shows this far around the sheet, and between it and the sidebar.
    static let sheetInset = SomewhereSpacing.s2
    static let sidebarWidth = SomewhereSpacing.s9 * 3 - SomewhereSpacing.s2
    /// Everything left and right of the sheet.
    static let chromeWidth = sidebarWidth + sheetInset * 3
    static let rowGap = SomewhereSpacing.s1 / 2
    /// The strip holding the window buttons, level with the toolbar on the sheet.
    static let titleBarHeight = SomewhereControlSize.regular.height
    static let titleBarInset = SomewhereSpacing.s2 + rowGap
    /// The window buttons: the first one's left edge, and their shared centre, from the window's top left.
    static let windowButtonsLeading = sheetInset + SomewhereSpacing.s4
    static let windowButtonsCentre = sheetInset + titleBarInset + titleBarHeight / 2
    static let windowButtonStep: CGFloat = 20
    /// The folded sidebar: a strip as wide as the window buttons, with an icon for each row.
    static let foldedSidebarWidth = SomewhereSpacing.s8
    static let foldedRowInset = SomewhereSpacing.s1 + rowGap
    static let foldedIconShift = rowGap
    static let foldedWindowButtonsLeading = sheetInset + rowGap
    static let foldedDividerWidth = SomewhereSpacing.s5
    /// Its buttons then sit at the start of the toolbar.
    static let sheetActionsWidth = SomewhereGroupSize.onSheet.width * 2 + rowGap * 3
    /// How far the toolbar moves over to clear them.
    static let sheetActionsClearance = contentPadding + sheetActionsWidth + SomewhereSpacing.s3
    /// The card size slider. Columns are at least this wide; the grid fits as many as the window allows.
    static let cardSizes = SomewhereSpacing.s9 * 1.5...SomewhereSpacing.s9 * 4.5
    static let defaultCardSize = SomewhereSpacing.s9 * 2.85
    static let gridSpacing = SomewhereSpacing.s3
    static let contentPadding = SomewhereSpacing.s4 + SomewhereSpacing.s1
    static let cardPadding = SomewhereSpacing.s4

    /// Width over height. Very tall screenshots and very wide banners are cropped to these,
    /// so one item can't take over a column.
    static let tallestAspectRatio: CGFloat = 0.4
    static let widestAspectRatio: CGFloat = 3
    /// Used for a picture whose size isn't known yet.
    static let fallbackAspectRatio: CGFloat = 4 / 3
    /// A colour card: a little wider than tall, like a paint chip.
    static let swatchAspectRatio: CGFloat = 5 / 4

    static let textCardLineLimit = 12
    /// The quotation mark hanging above a quote: its size, and the room it takes above the words.
    static let quoteMarkSize = SomewhereSpacing.s7
    static let quoteMarkHeight = SomewhereSpacing.s5
    static let stageQuoteMarkSize = SomewhereSpacing.s9
    static let stageQuoteMarkHeight = SomewhereSpacing.s6 + SomewhereSpacing.s2
    /// How far the marker reaches past the words on either side.
    static let markerOverhang: CGFloat = 3
    static let linkTitleLineLimit = 3
    static let postLineLimit = 8
    static let resizeDuration = 0.2

    // The toolbar.
    static let toolbarHeight = SomewhereSpacing.s8
    static let toolbarGap = SomewhereSpacing.s3
    static let searchWidth = SomewhereSpacing.s9 * 3
    /// The search field gives up this much before anything leaves the toolbar.
    static let minSearchWidth = SomewhereSpacing.s9 * 2
    /// Room for a place's name, such as "Unsorted".
    static let minTitleWidth = SomewhereSpacing.s9 + SomewhereSpacing.s4
    /// How far a long name shrinks before it is cut.
    static let titleScale: CGFloat = 0.85

    // Search results.
    static let resultThumbnail = CGSize(width: SomewhereSpacing.s9 * 1.5, height: SomewhereSpacing.s9)
    static let resultPlaceWidth = SomewhereSpacing.s9 * 1.5
    static let colourColumns = 5
    /// The Space icon picker.
    static let iconColumns = 7
    static let iconCell = SomewhereControlSize.regular.height
    static let iconPickerWidth = iconCell * CGFloat(iconColumns)
    static let iconRows = (SpaceIcon.all.count + iconColumns - 1) / iconColumns
    /// The tag editor above the selection bar.
    static let tagPanelWidth = SomewhereSpacing.s9 * 5

    // The detail view.
    static let detailInset = CGSize(width: SomewhereSpacing.s9, height: SomewhereSpacing.s7)
    static let detailPanelWidth = SomewhereContainer.sm
    /// In a small window the panel gives way, so the picture keeps at least half.
    static let detailPanelShare: CGFloat = 0.45
    static let scrimOpacity = 0.4

    // The inspector beside the grid.
    static let inspectorWidth = SomewhereSpacing.s9 * 4.25
    static let inspectorContentWidth = inspectorWidth - SomewhereSpacing.s5 * 2
    /// A picture at the top is no taller than this.
    static let inspectorPictureHeight = SomewhereSpacing.s9 * 2.5
    static let inspectorTabGap = SomewhereSpacing.s5 - SomewhereSpacing.s1 / 2
    static let inspectorSectionSpacing = SomewhereSpacing.s5 - SomewhereSpacing.s1
    static let inspectorNoteHeight = SomewhereSpacing.s9 - SomewhereSpacing.s1
    /// Between the chips that pick which kinds of save are shown.
    static let similarChipGap = SomewhereSpacing.s3
}

extension ItemType {
    /// Items shown as a picture filling the card.
    var isVisual: Bool {
        switch self {
        case .image, .screenshot, .gif, .video, .pdf: true
        case .link, .quote, .note, .colour, .post: false
        }
    }
}

/// What a card shows, worked out once from the item so the view and the size estimate agree.
enum CardContent: Equatable {
    case picture(aspectRatio: CGFloat?)
    /// A link with no picture. One with a picture shows only the picture.
    /// `details` are a product's price and shop, a book's author and year, and so on.
    case link(title: String, host: String?, details: [String] = [])
    /// Words saved from a page without quotation marks, with the page they came from.
    case highlight(String, source: String?)
    /// Words saved in quotation marks, with who said them when the selection says.
    case quote(String, speaker: String?)
    case note(String)
    /// A hex code, such as "#A4502B".
    case colour(String)
    /// Its first photo alone when it has one; otherwise its words, then who posted it and where.
    case post(text: String, author: String, site: String?, aspectRatio: CGFloat?)

    init(item: Item, aspectRatio: CGFloat?) {
        switch item.type {
        case .image, .screenshot, .gif, .video, .pdf:
            self = .picture(aspectRatio: aspectRatio)
        case .link where aspectRatio != nil:
            self = .picture(aspectRatio: aspectRatio)
        case .link:
            let host = item.source.site
            let title = item.title.isEmpty ? (host ?? item.source.url?.absoluteString ?? "") : item.title
            let details = item.details?.summary ?? []
            // A product's shop is usually the site, said once.
            let site = host.map(Self.siteName)
            let shown = details.filter { site == nil || Self.siteName($0) != site }
            self = .link(title: title, host: title == host ? nil : host, details: shown)
        case .quote:
            let text = item.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            switch SavedWords(text.isEmpty ? item.title : text) {
            case .highlight(let words):
                // A quote's title is the page it came from, unless it had to stand in for the words.
                let page = text.isEmpty || item.title.isEmpty ? item.source.site : item.title
                self = .highlight(words, source: page)
            case .quote(let words, let speaker):
                self = .quote(words, speaker: speaker)
            }
        case .note:
            self = .note(Self.words(of: item))
        case .colour:
            self = .colour(item.text ?? item.palette.first ?? "")
        case .post:
            let author = item.title.isEmpty ? (item.post?.handle ?? item.source.site ?? "") : item.title
            self = .post(text: Self.words(of: item, orTitle: false), author: author, site: item.post?.site, aspectRatio: aspectRatio)
        }
    }

    /// What VoiceOver reads. `nil` for pictures, which are read by title.
    var spokenText: String? {
        switch self {
        case .picture: nil
        case .link(let title, let host, let details): ([title] + details + [host].compactMap { $0 }).joined(separator: ", ")
        case .highlight(let text, _), .note(let text), .colour(let text): text
        case .quote(let text, let speaker): ([text] + [speaker].compactMap { $0 }).joined(separator: ", ")
        case .post(let text, let author, let site, _): ([author] + [site].compactMap { $0 } + [text]).joined(separator: ", ")
        }
    }

    private static func words(of item: Item, orTitle: Bool = true) -> String {
        let text = item.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return text.isEmpty && orTitle ? item.title : text
    }

    /// "etsy" for "Etsy", "etsy.com", "uk.etsy.com" and "etsy.co.uk", so a shop named after its site
    /// is found. For a host, the name just before its ending.
    private static func siteName(_ text: String) -> String {
        var labels = text.lowercased().split(separator: ".")
        if labels.count > 1 { labels.removeLast() }
        // Endings in two parts, such as ".co.uk".
        if labels.count > 1, let second = labels.last, ["co", "com", "org", "net", "ac", "gov", "edu", "ne", "or"].contains(second) {
            labels.removeLast()
        }
        return String((labels.last ?? "").filter { $0.isLetter || $0.isNumber })
    }
}

enum CardSizing {
    /// A picture's height at `width`, with its aspect ratio kept between the tallest and widest allowed.
    static func pictureHeight(aspectRatio: CGFloat?, width: CGFloat) -> CGFloat {
        let ratio = min(max(aspectRatio ?? LibraryMetrics.fallbackAspectRatio, LibraryMetrics.tallestAspectRatio), LibraryMetrics.widestAspectRatio)
        return (width / ratio).rounded()
    }

    /// The width of the save at the top of the inspector: a picture is as large as fits, keeping its shape;
    /// anything else is as wide as the panel.
    static func inspectorPreviewWidth(of content: CardContent) -> CGFloat {
        let ratio: CGFloat?
        switch content {
        case .picture(let own): ratio = own
        case .post(_, _, _, let own?): ratio = own
        case .colour: ratio = LibraryMetrics.swatchAspectRatio
        default: return LibraryMetrics.inspectorContentWidth
        }
        let atFullHeight = LibraryMetrics.inspectorPictureHeight / pictureHeight(aspectRatio: ratio, width: 1000) * 1000
        return min(atFullHeight.rounded(.down), LibraryMetrics.inspectorContentWidth)
    }

    /// The card's height at `width`. Exact, since the grid places every card by it.
    @MainActor static func height(of content: CardContent, width: CGFloat) -> CGFloat {
        let padding = LibraryMetrics.cardPadding
        let textWidth = textWidth(inCard: width)
        switch content {
        case .picture(let ratio):
            return pictureHeight(aspectRatio: ratio, width: width)
        case .link(let title, let host, let details):
            var height = padding * 2 + textHeight(title, style: .base.weight(.medium), width: textWidth, lineLimit: LibraryMetrics.linkTitleLineLimit)
            if host != nil { height += SomewhereSpacing.s1 + SomewhereTextStyle.sm.height(lines: 1) }
            if !details.isEmpty { height += SomewhereSpacing.s1 + SomewhereTextStyle.sm.height(lines: 1) }
            return height
        case .highlight(let text, let source):
            var height = padding * 2 + textHeight(text, style: .lg, width: textWidth, lineLimit: LibraryMetrics.textCardLineLimit)
            if source != nil { height += SomewhereSpacing.s3 + SomewhereTextStyle.sm.height(lines: 1) }
            return height
        case .quote(let text, let speaker):
            var height = padding * 2 + LibraryMetrics.quoteMarkHeight + textHeight(text, style: .quote, width: textWidth, lineLimit: LibraryMetrics.textCardLineLimit)
            if speaker != nil { height += SomewhereSpacing.s4 + SomewhereTextStyle.sm.height(lines: 1) }
            return height
        case .note(let text):
            return padding * 2 + textHeight(text, style: .base.weight(.medium), width: textWidth, lineLimit: LibraryMetrics.textCardLineLimit)
        case .colour:
            return pictureHeight(aspectRatio: LibraryMetrics.swatchAspectRatio, width: width)
        case .post(_, _, _, let ratio?):
            return pictureHeight(aspectRatio: ratio, width: width)
        case .post(let text, _, _, nil):
            var height = padding * 2 + SomewhereTextStyle.sm.height(lines: 1)
            if !text.isEmpty { height += textHeight(text, style: .base, width: textWidth, lineLimit: LibraryMetrics.postLineLimit) + SomewhereSpacing.s2 }
            return height
        }
    }

    /// The width words wrap at. In steps, so most of a window resize wraps nothing again.
    static func textWidth(inCard width: CGFloat) -> CGFloat {
        let step = SomewhereSpacing.s1
        return max(((width - LibraryMetrics.cardPadding * 2) / step).rounded(.down) * step, step)
    }

    private struct Words: Hashable {
        let text: String
        let weight: SomewhereFontWeight
        let size: CGFloat
        let lineLimit: Int
    }

    /// Words ready to be wrapped at any width. Setting them up is the slow part.
    private final class Typeset {
        let typesetter: CTTypesetter
        let length: Int
        var counted: (width: CGFloat, lines: Int)?

        init(_ words: Words, font: NSFont) {
            let string = NSAttributedString(string: words.text, attributes: [.font: font])
            typesetter = CTTypesetterCreateWithAttributedString(string)
            length = string.length
        }

        func lines(width: CGFloat, limit: Int) -> Int {
            if let counted, counted.width == width { return counted.lines }
            var start = 0, lines = 0
            while start < length, lines < limit {
                start += max(CTTypesetterSuggestLineBreak(typesetter, start, width), 1)
                lines += 1
            }
            counted = (width, max(lines, 1))
            return max(lines, 1)
        }
    }

    @MainActor private static var typeset: [Words: Typeset] = [:]
    private static let maxTypeset = 20_000
    /// More characters than fit on a line of the widest card, so a long note isn't typeset in full.
    static let maxLineLength = 250

    @MainActor static func textHeight(_ text: String, style: SomewhereTextStyle, width: CGFloat, lineLimit: Int) -> CGFloat {
        let words = Words(text: String(text.prefix(lineLimit * maxLineLength)), weight: style.weight, size: style.size, lineLimit: lineLimit)
        let known = typeset[words] ?? {
            if typeset.count >= maxTypeset { typeset = [:] }
            let new = Typeset(words, font: style.nsFont)
            typeset[words] = new
            return new
        }()
        return style.height(lines: known.lines(width: width, limit: lineLimit))
    }
}

extension SomewhereTextStyle {
    func height(lines: Int) -> CGFloat {
        nsFont.somewhereLineHeight * CGFloat(lines) + lineSpacing * CGFloat(lines - 1)
    }
}
