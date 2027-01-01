import AVKit
import PDFKit
import SwiftUI
import UniformTypeIdentifiers
import WebKit

/// The item itself, as large as fits: a picture, a playing GIF or video, or the words.
struct ItemStage: View {
    let model: LibraryModel
    let item: Item

    var body: some View {
        let original = model.store?.originalURL(for: item)
        switch item.type {
        case .pdf where original != nil:
            StagePDF(url: original!, page: item.source.url.flatMap(ItemDetailText.pageNumber))
                // A new view for each item, so the last one's document never stays.
                .id(item.id)
                .clipShape(cardShape)
        case .video where original.map(StageWebVideo.isNeeded) == true:
            StageWebVideo(url: original!)
                .id(item.id)
                .clipShape(cardShape)
                .aspectRatio(model.picture(for: item)?.aspectRatio, contentMode: .fit)
        case .video where original != nil:
            StageVideo(url: original!)
                .clipShape(cardShape)
                // The thumbnail has the video's shape, so there are no black bars.
                .aspectRatio(model.picture(for: item)?.aspectRatio, contentMode: .fit)
        case .gif where original != nil:
            StageGIF(url: original!)
                .frame(maxWidth: pointSize?.width, maxHeight: pointSize?.height)
        case .image, .screenshot, .gif, .video, .pdf:
            StagePicture(original: [.video, .pdf].contains(item.type) ? nil : original, preview: model.picture(for: item)?.url)
        case .link:
            if let picture = model.picture(for: item) {
                StagePicture(original: original, preview: picture.url)
            } else {
                StageText(text: item.title.isEmpty ? (item.source.url?.absoluteString ?? "") : item.title)
            }
        case .quote:
            StageSavedWords(content: CardContent(item: item, aspectRatio: nil))
        case .note:
            StageText(text: item.text ?? item.title)
        case .colour:
            StageSwatch(hex: item.text ?? "")
        case .post:
            StagePost(item: item, files: model.store?.fileURLs(for: item) ?? [], preview: model.picture(for: item)?.url)
                .id(item.id)
        }
    }

    /// A GIF is never drawn larger than it is.
    private var pointSize: CGSize? {
        model.snapshot.pixelSizes[item.id].map { CGSize(width: $0.width, height: $0.height) }
    }
}

private struct StagePicture: View {
    let original: URL?
    let preview: URL?

    @Environment(\.displayScale) private var displayScale
    @State private var image: CGImage?

    var body: some View {
        GeometryReader { proxy in
            let available = proxy.size
            let pixels = Int((max(available.width, available.height) * displayScale).rounded(.up))
            ZStack {
                // Something to hang the loading task on before there is a picture.
                Color.clear
                if let image {
                    Image(decorative: image, scale: displayScale)
                        .resizable()
                        .scaledToFit()
                        .clipShape(cardShape)
                        .overlay(cardShape.strokeBorder(SomewhereColor.border, lineWidth: SomewhereStroke.hairline).blendMode(.multiply))
                        // Small pictures stay their own size, where they're sharp.
                        .frame(maxWidth: CGFloat(image.width) / displayScale, maxHeight: CGFloat(image.height) / displayScale)
                        // From the thumbnail to the original, which can be larger.
                        .animatesLayout(.somewhereQuick, with: image.width)
                        .transition(.opacity.animation(.somewhereQuick))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .task(id: ThumbnailCache.bucket(pixels)) {
                guard available.width > 0 else { return }
                // The grid's thumbnail first, so there's something to see while the original decodes.
                if image == nil, let preview {
                    let small = await ThumbnailCache.shared.image(at: preview, maxPixelSize: Thumbnailer.maxPixelSize)
                    if let small { image = small }
                }
                if let original, let full = await ThumbnailCache.shared.image(at: original, maxPixelSize: pixels) {
                    image = full
                }
            }
        }
    }
}

/// AppKit's image view plays GIFs by itself.
private struct StageGIF: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> NSImageView {
        let view = NSImageView()
        view.imageScaling = .scaleProportionallyUpOrDown
        view.animates = true
        view.image = NSImage(contentsOf: url)
        // Takes the space it's given instead of insisting on the picture's size.
        for axis in [NSLayoutConstraint.Orientation.horizontal, .vertical] {
            view.setContentCompressionResistancePriority(.defaultLow, for: axis)
            view.setContentHuggingPriority(.defaultLow, for: axis)
        }
        return view
    }

    func updateNSView(_ view: NSImageView, context: Context) {}
}

/// AppKit's player rather than SwiftUI's `VideoPlayer`, which crashes unless something else
/// in the app has already loaded AVKit.
private struct StageVideo: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .inline
        view.player = AVPlayer(url: url)
        view.player?.play()
        return view
    }

    func updateNSView(_ view: AVPlayerView, context: Context) {
        // Covered by Settings, where its controls can't be reached.
        if !context.environment.isEnabled { view.player?.pause() }
    }

    static func dismantleNSView(_ view: AVPlayerView, coordinator: ()) {
        view.player?.pause()
        view.player = nil
    }
}

/// Every page, opened at the one it was saved from.
private struct StagePDF: NSViewRepresentable {
    let url: URL
    let page: Int?

    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        view.backgroundColor = .clear
        view.pageShadowsEnabled = false
        view.autoScales = true
        view.document = PDFDocument(url: url)
        if let page, let page = view.document?.page(at: page - 1) { view.go(to: page) }
        return view
    }

    func updateNSView(_ view: PDFView, context: Context) {}
}

/// WebM, which AVFoundation can't play but WebKit can. Only this one file can be read, and nothing
/// in it runs.
private struct StageWebVideo: NSViewRepresentable {
    let url: URL

    static func isNeeded(for url: URL) -> Bool {
        ["webm", "ogv", "ogm"].contains(url.pathExtension.lowercased())
    }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        configuration.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.loadFileURL(url, allowingReadAccessTo: url)
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) {
        if !context.environment.isEnabled { view.pauseAllMediaPlayback() }
    }

    static func dismantleNSView(_ view: WKWebView, coordinator: ()) {
        view.pauseAllMediaPlayback()
    }
}

/// A post's photos or video, one at a time, above its words.
private struct StagePost: View {
    let item: Item
    let files: [URL]
    let preview: URL?

    @State private var index = 0

    var body: some View {
        VStack(spacing: SomewhereSpacing.s5) {
            if let file = files.indices.contains(index) ? files[index] : files.first {
                Group {
                    if StageWebVideo.isNeeded(for: file) {
                        StageWebVideo(url: file)
                    } else if UTType(filenameExtension: file.pathExtension)?.conforms(to: .movie) == true {
                        StageVideo(url: file).clipShape(cardShape)
                    } else if file.pathExtension.lowercased() == "gif" {
                        StageGIF(url: file)
                    } else {
                        StagePicture(original: file, preview: index == 0 ? preview : nil)
                    }
                }
                .id(file)
                .transition(.identity)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .fadesIn(with: index)
                if files.count > 1 {
                    HStack(spacing: SomewhereSpacing.s3) {
                        SomewhereIconButton(String(localized: "Previous"), icon: .leftLine) { index -= 1 }
                            .disabled(index == 0)
                        Text("\(index + 1) of \(files.count)")
                            .somewhereText(.sm)
                            .foregroundStyle(SomewhereColor.textMuted)
                            .monospacedDigit()
                            .contentTransition(.numericText(value: Double(index)))
                            .animatesLayout(.somewhereQuick, with: index)
                        SomewhereIconButton(String(localized: "Next"), icon: .rightLine) { index += 1 }
                            .disabled(index == files.count - 1)
                    }
                }
            }
            if let text = item.text, !text.isEmpty {
                if files.isEmpty {
                    StageText(text: text)
                } else {
                    ScrollView {
                        Text(text)
                            .somewhereText(.base)
                            .foregroundStyle(SomewhereColor.text)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxWidth: SomewhereContainer.sm, maxHeight: SomewhereSpacing.s9 * 3)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

private struct StageSwatch: View {
    let hex: String

    var body: some View {
        let colour = NSColor(hexString: hex)
        cardShape
            .fill(colour.map { Color(nsColor: $0) } ?? SomewhereColor.surface)
            .overlay(alignment: .bottomLeading) {
                Text(verbatim: hex)
                    .somewhereText(.title)
                    .foregroundStyle(colour?.isLight == false ? SomewhereColor.bg : SomewhereColor.text)
                    .textSelection(.enabled)
                    .padding(SomewhereSpacing.s6)
            }
            .aspectRatio(LibraryMetrics.swatchAspectRatio, contentMode: .fit)
            .frame(maxWidth: SomewhereContainer.sm)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct StageText: View {
    let text: String

    var body: some View {
        ViewThatFits(in: .vertical) {
            words
            ScrollView { words }
        }
        .frame(maxWidth: SomewhereContainer.sm)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var words: some View {
        Text(text)
            .somewhereText(.lg)
            .foregroundStyle(SomewhereColor.text)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A highlight or a quote, as its card in the grid shows it, only larger.
struct StageSavedWords: View {
    let content: CardContent

    var body: some View {
        GeometryReader { proxy in
            let width = min(proxy.size.width, SomewhereContainer.sm)
            ScrollView {
                card(width: width)
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollIndicators(.automatic)
        }
    }

    private func card(width: CGFloat) -> some View {
        let padding = SomewhereSpacing.s6
        return VStack(alignment: .leading, spacing: .zero) {
            switch content {
            case .highlight(let text, let source):
                MarkedText(text: text, style: .passage, width: width - padding * 2)
                    .textSelection(.enabled)
                if let source {
                    Text(source)
                        .somewhereText(.sm)
                        .foregroundStyle(SomewhereColor.textMuted)
                        .padding(.top, SomewhereSpacing.s5)
                }
            case .quote(let text, let speaker):
                QuoteMark(size: LibraryMetrics.stageQuoteMarkSize, height: LibraryMetrics.stageQuoteMarkHeight)
                Text(text)
                    .somewhereText(.title)
                    .foregroundStyle(SomewhereColor.text)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                if let speaker {
                    Text(speaker)
                        .somewhereText(.sm)
                        .foregroundStyle(SomewhereColor.textMuted)
                        .padding(.top, SomewhereSpacing.s5)
                }
            default:
                EmptyView()
            }
        }
        .frame(width: width - padding * 2, alignment: .leading)
        .padding(padding)
        .background(cardShape.fill(SomewhereColor.bg))
        .overlay { CardRing() }
    }
}
