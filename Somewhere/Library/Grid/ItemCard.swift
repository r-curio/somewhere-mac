import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

/// One card in the grid. Saved content carries the colour; the card around it stays neutral.
/// No card names its type: a quote looks like a quote, a screenshot like a screenshot.
struct ItemCard: View {
    let item: Item
    let picture: CardPicture?
    var icon: URL?
    /// The saved file, when it moves: a GIF or a video. Plays muted while the pointer is over the card.
    var motion: URL?
    let width: CGFloat

    var body: some View {
        let content = CardContent(item: item, aspectRatio: picture?.aspectRatio)
        Group {
            switch content {
            case .picture(let ratio):
                PictureCard(item: item, url: picture?.url, aspectRatio: ratio, motion: motion, width: width)
            case .link(let title, let host, let details):
                LinkCard(title: title, host: host, details: details, icon: icon, width: width)
            case .highlight(let text, let source):
                HighlightCard(text: text, source: source, width: width)
            case .quote(let text, let speaker):
                QuoteCard(text: text, speaker: speaker, width: width)
            case .note(let text):
                TextCard(text: text, style: SomewhereTextStyle.base.weight(.medium), fill: SomewhereColor.surface, outlined: false, width: width)
            case .colour(let hex):
                SwatchCard(hex: hex, width: width)
            case .post(_, _, _, let ratio?, let photos):
                // A post with a photo or video is shown as the picture alone, like a link with one.
                PictureCard(item: item, url: picture?.url, aspectRatio: ratio, motion: motion, photos: photos, width: width)
            case .post(let text, let author, let site, nil, _):
                PostCard(text: text, author: author, site: site, width: width)
            }
        }
        .frame(width: width)
        // Spelled out: a loaded picture has no words of its own for VoiceOver to read.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(content.spokenText ?? (item.title.isEmpty ? "\(item.type.name), \(ItemDetailText.saved(item))" : item.title))
        .accessibilityValue(item.isUnsorted ? Text("Unsorted") : Text(verbatim: ""))
    }
}

let cardShape = RoundedRectangle(cornerRadius: SomewhereRadius.md, style: .continuous)

/// Images, screenshots, GIFs, videos, and links and posts with a picture: the picture fills the card.
private struct PictureCard: View {
    let item: Item
    let url: URL?
    let aspectRatio: CGFloat?
    var motion: URL?
    /// A post's photos, counted when there's more than one.
    var photos = 0
    let width: CGFloat

    @State private var isHovered = false
    /// Off while the detail view or Settings covers the grid, which can keep the pointer from ever leaving.
    @Environment(\.isEnabled) private var isEnabled

    private var isPlaying: Bool { isHovered && isEnabled && motion != nil }

    var body: some View {
        let height = CardSizing.pictureHeight(aspectRatio: aspectRatio, width: width)
        CardImage(url: url, placeholder: Color(hexString: item.palette.first) ?? SomewhereColor.surface, width: width)
            .frame(width: width, height: height)
            .overlay {
                // Over the still, which shows until the first frame is ready.
                if isPlaying, let motion {
                    CardMotion(url: motion)
                        .aspectRatio(aspectRatio ?? LibraryMetrics.fallbackAspectRatio, contentMode: .fill)
                        .frame(width: width, height: height)
                        .clipped()
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .topTrailing) {
                if let mark, !isPlaying {
                    StatusMark(icon: mark)
                        .padding(SomewhereSpacing.s3)
                }
            }
            .overlay(alignment: .topLeading) {
                // There are more to see in the detail view.
                if photos > 1 {
                    Text(verbatim: "\(photos)")
                        .somewhereText(SomewhereTextStyle.xs.weight(.medium))
                        .foregroundStyle(SomewhereColor.text)
                        .frame(minWidth: SomewhereSpacing.s5, minHeight: SomewhereSpacing.s5)
                        .background(Capsule().fill(SomewhereColor.bg))
                        .padding(SomewhereSpacing.s3)
                }
            }
            .clipShape(cardShape)
            .overlay(PictureEdge())
            .onHover { isHovered = $0 }
            // Covered views may never hear that the pointer left; start again from still.
            .onChange(of: isEnabled) { _, enabled in if !enabled { isHovered = false } }
    }

    /// For what a still picture doesn't show: that it plays, or has more pages.
    private var mark: SomewhereIconName? {
        switch item.type {
        case .video: .playFill
        case .pdf: .pdfLine
        case .post where motion.map(CardMotion.isVideo) == true: .playFill
        default: nil
        }
    }
}

/// A GIF or a silent video, looping. Made when the pointer arrives and let go when it leaves,
/// so only the card under the pointer decodes anything.
struct CardMotion: NSViewRepresentable {
    let url: URL

    /// Whether the grid can play this file. WebM and Ogg need WebKit, which is too heavy for a card.
    static func plays(_ url: URL) -> Bool {
        url.pathExtension.lowercased() == "gif" || isVideo(url)
    }

    /// A film AVFoundation can open, such as MP4 or QuickTime. Not AVI or MKV, which are movies it can't play.
    static func isVideo(_ url: URL) -> Bool {
        guard let type = UTType(filenameExtension: url.pathExtension), type.conforms(to: .movie) else { return false }
        return playableTypes.contains(type.identifier)
    }

    private static let playableTypes = Set(AVURLAsset.audiovisualTypes().map(\.rawValue))

    func makeNSView(context: Context) -> NSView {
        if Self.isVideo(url) { return LoopingVideoView(url: url) }
        // AppKit's image view plays GIFs by itself. Stretched to the frame, which SwiftUI keeps at the GIF's own shape.
        let view = NSImageView()
        view.imageScaling = .scaleAxesIndependently
        view.animates = true
        view.image = NSImage(contentsOf: url)
        for axis in [NSLayoutConstraint.Orientation.horizontal, .vertical] {
            view.setContentCompressionResistancePriority(.defaultLow, for: axis)
            view.setContentHuggingPriority(.defaultLow, for: axis)
        }
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {}

    static func dismantleNSView(_ view: NSView, coordinator: ()) {
        (view as? LoopingVideoView)?.stop()
    }
}

/// Muted, on repeat, filling its bounds.
private final class LoopingVideoView: NSView {
    private let player = AVQueuePlayer()
    private var looper: AVPlayerLooper?

    init(url: URL) {
        super.init(frame: .zero)
        let layer = AVPlayerLayer(player: player)
        // Cropped, not stretched: a post's cover may not be the video's own shape.
        layer.videoGravity = .resizeAspectFill
        layer.backgroundColor = .clear
        self.layer = layer
        wantsLayer = true
        player.isMuted = true
        looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
        player.play()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func stop() {
        player.pause()
        looper?.disableLooping()
        looper = nil
        player.removeAllItems()
    }
}

/// A link with no picture: its title and the site it's on. A link with a picture is shown as the picture alone.
private struct LinkCard: View {
    let title: String
    let host: String?
    let details: [String]
    let icon: URL?
    let width: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: .zero) {
            VStack(alignment: .leading, spacing: SomewhereSpacing.s1) {
                Text(title)
                    .somewhereText(SomewhereTextStyle.base.weight(.medium))
                    .foregroundStyle(SomewhereColor.text)
                    .lineLimit(LibraryMetrics.linkTitleLineLimit)
                    .frame(width: CardSizing.textWidth(inCard: width), alignment: .leading)
                if let first = details.first {
                    // Such as the price, then the shop.
                    HStack(spacing: SomewhereSpacing.s2) {
                        Text(first)
                            .somewhereText(SomewhereTextStyle.sm.weight(.medium))
                            .foregroundStyle(SomewhereColor.text)
                            .layoutPriority(1)
                        if details.count > 1 {
                            Text(details[1])
                                .somewhereText(.sm)
                                .foregroundStyle(SomewhereColor.textMuted)
                        }
                    }
                    .lineLimit(1)
                    .frame(height: SomewhereTextStyle.sm.height(lines: 1))
                }
                if let host {
                    HStack(spacing: SomewhereSpacing.s2) {
                        if let icon {
                            CardImage(url: icon, placeholder: .clear, width: SomewhereIconSize.menuArrow)
                                .frame(width: SomewhereIconSize.menuArrow, height: SomewhereIconSize.menuArrow)
                        }
                        Text(host)
                            .somewhereText(.sm)
                            .foregroundStyle(SomewhereColor.textMuted)
                            .lineLimit(1)
                    }
                    // The words alone set the height, which the grid has already worked out.
                    .frame(height: SomewhereTextStyle.sm.height(lines: 1))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(LibraryMetrics.cardPadding)
        }
        .background(SomewhereColor.surface)
        .clipShape(cardShape)
    }
}

/// Notes, on the surface fill. The words keep their own punctuation.
private struct TextCard: View {
    let text: String
    let style: SomewhereTextStyle
    let fill: Color
    let outlined: Bool
    let width: CGFloat

    var body: some View {
        Text(text)
            .somewhereText(style)
            .foregroundStyle(SomewhereColor.text)
            .lineLimit(LibraryMetrics.textCardLineLimit)
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: CardSizing.textWidth(inCard: width), alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(LibraryMetrics.cardPadding)
            .background(cardShape.fill(fill))
            .overlay {
                if outlined { CardRing() }
            }
    }
}

/// Just outside a white card, as around the white controls in the toolbar.
struct CardRing: View {
    var body: some View {
        RoundedRectangle(cornerRadius: SomewhereRadius.md + SomewhereStroke.hairline, style: .continuous)
            .strokeBorder(SomewhereColor.ring, lineWidth: SomewhereStroke.hairline)
            .padding(-SomewhereStroke.hairline)
    }
}

/// Words marked on a page: each line on a highlighter band, and the page they came from.
private struct HighlightCard: View {
    let text: String
    let source: String?
    let width: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: SomewhereSpacing.s3) {
            MarkedText(text: text, style: .lg, width: CardSizing.textWidth(inCard: width), lineLimit: LibraryMetrics.textCardLineLimit)
            if let source {
                Text(source)
                    .somewhereText(.sm)
                    .foregroundStyle(SomewhereColor.textMuted)
                    .lineLimit(1)
                    .frame(height: SomewhereTextStyle.sm.height(lines: 1))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(LibraryMetrics.cardPadding)
        .background(cardShape.fill(SomewhereColor.bg))
        .overlay { CardRing() }
    }
}

/// Words someone said: a quotation mark hanging above them in indigo, then who said them.
private struct QuoteCard: View {
    let text: String
    let speaker: String?
    let width: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: .zero) {
            QuoteMark(size: LibraryMetrics.quoteMarkSize, height: LibraryMetrics.quoteMarkHeight)
            Text(text)
                .somewhereText(.quote)
                .foregroundStyle(SomewhereColor.text)
                .lineLimit(LibraryMetrics.textCardLineLimit)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: CardSizing.textWidth(inCard: width), alignment: .leading)
            if let speaker {
                Text(speaker)
                    .somewhereText(.sm)
                    .foregroundStyle(SomewhereColor.textMuted)
                    .lineLimit(1)
                    .frame(height: SomewhereTextStyle.sm.height(lines: 1))
                    .padding(.top, SomewhereSpacing.s4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(LibraryMetrics.cardPadding)
        .background(cardShape.fill(SomewhereColor.bg))
        .overlay { CardRing() }
    }
}

/// The opening quotation mark, in Zen Old Mincho, in a box `height` tall. Zen Old Mincho sets the mark
/// well below the top of its line, so it is moved by its own measurements until its ink touches the
/// box's top and left edges, level with the words below.
struct QuoteMark: View {
    let size: CGFloat
    let height: CGFloat

    var body: some View {
        let ink = Self.ink(size: size)
        Text(verbatim: Self.mark)
            .font(SomewhereFonts.display(size: size))
            .foregroundStyle(SomewhereColor.brand)
            .fixedSize()
            .offset(x: -ink.minX, y: -ink.top)
            .frame(width: ink.width, height: height, alignment: .topLeading)
            .accessibilityHidden(true)
    }

    private static let mark = "“"

    /// Where the mark's ink starts, measured from the top left of its line, and how wide it is.
    private static func ink(size: CGFloat) -> (minX: CGFloat, top: CGFloat, width: CGFloat) {
        let font = SomewhereFonts.nsDisplay(size: size)
        var character = UniChar(mark.utf16.first!)
        var glyph = CGGlyph(0)
        guard CTFontGetGlyphsForCharacters(font, &character, &glyph, 1) else { return (0, 0, size) }
        let box = font.boundingRect(forCGGlyph: glyph)
        // SwiftUI rounds the ascender when it lays out the line (see `somewhereLineHeight`).
        return (box.minX, font.ascender.rounded() - box.maxY, box.width)
    }
}

/// A colour: the card is the colour, with its hex code on it.
private struct SwatchCard: View {
    let hex: String
    let width: CGFloat

    var body: some View {
        let colour = NSColor(hexString: hex)
        Rectangle()
            .fill(colour.map { Color(nsColor: $0) } ?? SomewhereColor.surface)
            .frame(width: width, height: CardSizing.pictureHeight(aspectRatio: LibraryMetrics.swatchAspectRatio, width: width))
            .overlay(alignment: .bottomLeading) {
                Text(verbatim: hex)
                    .somewhereText(.sm.weight(.medium))
                    .foregroundStyle(colour?.isLight == false ? SomewhereColor.bg : SomewhereColor.text)
                    .padding(LibraryMetrics.cardPadding)
            }
            .clipShape(cardShape)
            .overlay(PictureEdge())
    }
}

/// A post: its first photo, its words, then who posted it and where.
private struct PostCard: View {
    let text: String
    let author: String
    let site: String?
    let width: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: .zero) {
            VStack(alignment: .leading, spacing: SomewhereSpacing.s2) {
                if !text.isEmpty {
                    Text(text)
                        .somewhereText(.base)
                        .foregroundStyle(SomewhereColor.text)
                        .lineLimit(LibraryMetrics.postLineLimit)
                        .frame(width: CardSizing.textWidth(inCard: width), alignment: .leading)
                }
                HStack(spacing: SomewhereSpacing.s2) {
                    Text(author)
                        .somewhereText(SomewhereTextStyle.sm.weight(.medium))
                        .foregroundStyle(SomewhereColor.text)
                        .layoutPriority(1)
                    if let site {
                        Text(site)
                            .somewhereText(.sm)
                            .foregroundStyle(SomewhereColor.textMuted)
                    }
                }
                .lineLimit(1)
                .frame(height: SomewhereTextStyle.sm.height(lines: 1))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(LibraryMetrics.cardPadding)
        }
        .background(SomewhereColor.bg)
        .clipShape(cardShape)
        .overlay { CardRing() }
    }
}

/// A small round mark on a picture, such as the play mark on a video.
private struct StatusMark: View {
    let icon: SomewhereIconName

    var body: some View {
        SomewhereIcon(icon, size: SomewhereIconSize.small)
            .foregroundStyle(SomewhereColor.text)
            .frame(width: SomewhereSpacing.s5, height: SomewhereSpacing.s5)
            .background(Circle().fill(SomewhereColor.bg))
    }
}

/// A hairline that shows on light pictures, so they don't melt into the white page,
/// and all but disappears on dark ones.
struct PictureEdge: View {
    var body: some View {
        cardShape
            .strokeBorder(SomewhereColor.border, lineWidth: SomewhereStroke.hairline)
            .blendMode(.multiply)
            .allowsHitTesting(false)
    }
}

/// Draws a picture filling its frame, decoded at the size it's shown.
/// Shows the item's main colour until the picture is ready.
struct CardImage: View {
    let url: URL?
    let placeholder: Color
    let width: CGFloat

    @Environment(\.displayScale) private var displayScale
    @State private var image: CGImage?

    private var maxPixelSize: Int { Int((width * displayScale).rounded(.up)) }

    var body: some View {
        placeholder
            .overlay {
                if let image = image ?? url.flatMap({ ThumbnailCache.shared.cachedImage(at: $0, maxPixelSize: maxPixelSize) }) {
                    Image(decorative: image, scale: displayScale)
                        .resizable()
                        .scaledToFill()
                }
            }
            .clipped()
            .task(id: TaskID(url: url, size: ThumbnailCache.bucket(maxPixelSize))) {
                guard let url else {
                    image = nil
                    return
                }
                image = await ThumbnailCache.shared.image(at: url, maxPixelSize: maxPixelSize)
            }
    }

    private struct TaskID: Equatable {
        let url: URL?
        let size: Int
    }
}

extension Color {
    /// A colour from a saved item's palette (`#RRGGBB`). Content colour only; the
    /// interface itself uses the palette tokens.
    init?(hexString: String?) {
        guard let colour = NSColor(hexString: hexString) else { return nil }
        self.init(nsColor: colour)
    }
}

extension NSColor {
    convenience init?(hexString: String?) {
        guard var hex = hexString?.trimmingCharacters(in: .whitespaces) else { return nil }
        if hex.hasPrefix("#") { hex.removeFirst() }
        guard hex.count == 6, let value = UInt32(hex, radix: 16) else { return nil }
        self.init(rgb: value)
    }

    /// Whether dark words read better on it than light ones.
    var isLight: Bool {
        guard let rgb = usingColorSpace(.sRGB) else { return true }
        func linear(_ c: CGFloat) -> CGFloat { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let luminance = 0.2126 * linear(rgb.redComponent) + 0.7152 * linear(rgb.greenComponent) + 0.0722 * linear(rgb.blueComponent)
        // Where black and white words have the same contrast.
        return luminance > 0.179
    }
}
