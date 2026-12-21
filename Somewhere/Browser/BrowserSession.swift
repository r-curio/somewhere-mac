import CoreGraphics
import Foundation
import ImageIO
import OSLog
import UniformTypeIdentifiers

/// What the Chrome extension can ask for, and the answers. A file arrives in pieces, because Chrome
/// limits how long one message can be:
///
///     save   kind, title, pageURL, text     starts a save. A link can have `structuredData`, the page's
///                                           JSON-LD blocks, and `meta`, its meta tags by name. `kind` is file, link, quote or colour, whose
///                                           text is a hex code. A file with `screenshot` true is one
///     file   role                           starts a file: original, cover, icon, or extra, which a post
///                                           can send several of, for its other photos
///     data   base64, ack                    its next piece. Answered with `more` only if `ack` is true
///     end                                   saved, duplicate or failed
///     youtube   pageURL, title              downloads one YouTube video and saves its MP4
///     tags                                  every tag in the library, most used first
///     addTag, removeTag                     id, tag: the item's tags after the change
///     note                                  id, text: done, unless `known` is given and the note is none of those
///
/// The edits can carry a `deadline` in milliseconds since 1970, after which they aren't made.
actor BrowserSession {
    private let store: LibraryStore
    private let browser: FrontmostApp?
    private let maxByteCount: Int64
    private let youtube: YouTubeDownload
    private var incoming: Incoming?

    private static let logger = Logger(subsystem: "com.rcurio.Nen", category: "Browser")
    private static let maxTitleLength = 200
    private static let maxNoteLength = 10_000
    private static let maxTextLength = 100_000
    /// Far more than anyone picks from, and keeps the answer well under Chrome's 1 MB limit.
    private static let maxTags = 500
    private static let thumbnailPixelSize = 168
    private static let linkReadingTime = Duration.seconds(8)

    private enum Kind: String {
        /// A picture, GIF, video or PDF. Which one comes from its contents.
        case file
        /// A page, with its lead picture as the original or its site's icon.
        case link
        case quote
        case colour
        /// From a social site. `post` holds its site, handle and when it was posted.
        case post
    }

    private enum Role: String {
        case original
        /// A picture for a video that macOS can't read.
        case cover
        case icon
        /// A post's other photos, in order. The only role that can come more than once.
        case extra
    }

    private enum Slot: Equatable {
        case role(Role)
        case extra(Int)
    }

    /// A post's photos, the original included.
    private static let maxPostFiles = 20

    private struct Incoming {
        var kind: Kind
        var isScreenshot: Bool
        var details: LinkDetails?
        var title: String
        var text: String
        var pageURL: URL?
        var folder: URL
        var files: [Role: IncomingFile] = [:]
        var extras: [IncomingFile] = []
        var current: Slot?
        var post: PostDetails?

        func file(at slot: Slot) -> IncomingFile? {
            switch slot {
            case .role(let role): files[role]
            case .extra(let index): extras.indices.contains(index) ? extras[index] : nil
            }
        }

        mutating func setFile(_ file: IncomingFile, at slot: Slot) {
            switch slot {
            case .role(let role): files[role] = file
            case .extra(let index): if extras.indices.contains(index) { extras[index] = file }
            }
        }
    }

    private struct IncomingFile {
        var url: URL
        var handle: FileHandle
        var byteCount: Int64 = 0
        var hasNoLimit = false
        var failure: Failure?
    }

    /// Sent to the extension, which has the words for each.
    private enum Failure: String, Error {
        case unsupported, tooLarge, library, invalid, changed
    }

    init(
        store: LibraryStore, browser: FrontmostApp?, maxByteCount: Int64 = PasteboardImport.maxByteCount,
        youtube: YouTubeDownload = YouTubeDownload()
    ) {
        self.store = store
        self.browser = browser
        self.maxByteCount = maxByteCount
        self.youtube = youtube
    }

    func reply(to message: JSONValue) async -> JSONValue? {
        let fields = message.object ?? [:]
        do {
            switch fields["type"]?.string {
            case "save":
                try start(fields)
                return nil
            case "file":
                try startFile(fields)
                return nil
            case "data":
                receive(fields)
                return fields["ack"] == true ? ["type": "more"] : nil
            case "end":
                return try await finish()
            case "youtube":
                return try await saveYouTubeVideo(fields)
            case "tags":
                return ["type": "tags", "tags": .strings(try allTags())]
            case "addTag":
                guard let tag = fields["tag"]?.string.flatMap(Tags.normalised) else { throw Failure.invalid }
                let known = try allTags(limit: .max).first { Tags.matches($0, tag) } ?? tag
                return try edit(fields) { $0.tags = Tags.adding(known, to: $0.tags) }
            case "removeTag":
                guard let tag = fields["tag"]?.string else { throw Failure.invalid }
                return try edit(fields) {
                    let left = Tags.removing(tag, from: $0.tags)
                    $0.tags = left == $0.tags ? Tags.removing(Tags.normalised(tag) ?? tag, from: left) : left
                }
            case "note":
                guard let text = fields["text"]?.string else { throw Failure.invalid }
                let note = Self.note(text)
                let known = fields["known"]?.array.map { $0.map { Self.note($0.string ?? "") } + [note] }
                var wasChanged = false
                let reply = try edit(fields) {
                    // Written in the app since: the newer words stay.
                    wasChanged = known.map { [current = $0.note] in !$0.contains(current) } ?? false
                    if !wasChanged { $0.note = note }
                }
                guard !wasChanged else { throw Failure.changed }
                return reply
            default:
                throw Failure.invalid
            }
        } catch let failure as YouTubeDownload.Failure {
            return ["type": "failed", "reason": .string(failure.rawValue)]
        } catch let failure as Failure {
            return Self.failed(failure)
        } catch {
            Self.logger.error("Could not answer the extension: \(error)")
            return Self.failed(.library)
        }
    }

    /// Throws away a file that never finished arriving.
    func close() {
        guard let incoming else { return }
        (Array(incoming.files.values) + incoming.extras).forEach { try? $0.handle.close() }
        try? FileManager.default.removeItem(at: incoming.folder)
        self.incoming = nil
    }

    private static func failed(_ failure: Failure) -> JSONValue {
        ["type": "failed", "reason": .string(failure.rawValue)]
    }

    // MARK: - Saving

    private func start(_ fields: [String: JSONValue]) throws {
        close()
        guard let kind = fields["kind"]?.string.flatMap(Kind.init) else { throw Failure.invalid }
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "Somewhere-browser-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let title = (fields["title"]?.string ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " ")
        incoming = Incoming(
            kind: kind,
            isScreenshot: fields["screenshot"] == true,
            details: Self.details(fields),
            title: String(title.prefix(Self.maxTitleLength)),
            text: String((fields["text"]?.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maxTextLength)),
            pageURL: fields["pageURL"]?.string.flatMap(URL.init(string:)).flatMap(PasteboardImport.webAddress),
            folder: folder,
            post: Self.post(fields["post"])
        )
    }

    private func startFile(_ fields: [String: JSONValue]) throws {
        guard var current = incoming, let role = fields["role"]?.string.flatMap(Role.init) else { throw Failure.invalid }
        if role == .extra {
            guard current.kind == .post, current.extras.count < Self.maxPostFiles - 1 else { throw Failure.invalid }
        } else if current.files[role] != nil {
            throw Failure.invalid
        }
        // No extension: what it is comes from its contents, never from what the web page says.
        let name = role == .extra ? "extra-\(current.extras.count + 1)" : role.rawValue
        let url = current.folder.appending(path: name, directoryHint: .notDirectory)
        try Data().write(to: url)
        let file = IncomingFile(url: url, handle: try FileHandle(forWritingTo: url))
        if role == .extra {
            current.extras.append(file)
            current.current = .extra(current.extras.count - 1)
        } else {
            current.files[role] = file
            current.current = .role(role)
        }
        incoming = current
    }

    /// Problems are kept for `finish()`, since the extension isn't listening until then.
    private func receive(_ fields: [String: JSONValue]) {
        guard let slot = incoming?.current, var file = incoming.flatMap({ $0.file(at: slot) }), file.failure == nil else { return }
        defer { incoming?.setFile(file, at: slot) }
        guard let data = fields["base64"]?.string.flatMap({ Data(base64Encoded: $0) }) else {
            file.failure = .invalid
            return
        }
        // Videos have no limit, and show what they are in their first bytes.
        if file.byteCount == 0, slot == .role(.original) { file.hasNoLimit = FileSniffer.videoType(data.prefix(1024)) != nil }
        file.byteCount += Int64(data.count)
        guard file.hasNoLimit || file.byteCount <= maxByteCount else {
            file.failure = .tooLarge
            return
        }
        do {
            try file.handle.write(contentsOf: data)
        } catch {
            Self.logger.error("Could not keep a piece of a file: \(error)")
            file.failure = .library
        }
    }

    private func finish() async throws -> JSONValue {
        guard let current = incoming else { throw Failure.invalid }
        defer { close() }
        try (Array(current.files.values) + current.extras).forEach { try $0.handle.close() }
        switch current.kind {
        case .file: return try await finishFile(current)
        case .link: return try await finishLink(current)
        case .quote: return try await finishQuote(current)
        case .colour: return try await finishColour(current)
        case .post: return try await finishPost(current)
        }
    }

    private func finishFile(_ current: Incoming) async throws -> JSONValue {
        guard let file = current.files[.original] else { throw Failure.invalid }
        if let failure = file.failure { throw failure }
        guard var candidate = plan(for: file.url, pageURL: current.pageURL), case .file(_, let fileExtension)? = candidate.original else {
            throw Failure.unsupported
        }
        if let existing = store.item(withOriginal: file.url, fileExtension: fileExtension) {
            return saved(existing, as: "duplicate")
        }
        candidate.item.title = current.title
        if current.isScreenshot, candidate.item.type == .image { candidate.item.type = .screenshot }
        let cover = current.files[.cover].flatMap { picture(in: $0) }
        return saved(try await DropImporter.write(candidate, cover: cover, to: store), as: "saved")
    }

    private func saveYouTubeVideo(_ fields: [String: JSONValue]) async throws -> JSONValue {
        guard let address = fields["pageURL"]?.string, let url = YouTubeDownload.videoURL(address) else {
            throw Failure.invalid
        }
        let store = self.store
        let matches: @Sendable (Item) -> Bool = { item in
            item.type == .video && item.source.url.flatMap { YouTubeDownload.videoURL($0.absoluteString) } == url
                && store.originalURL(for: item).map { FileManager.default.fileExists(atPath: $0.path) } == true
        }
        if let existing = try store.allItems().first(where: matches) { return saved(existing, as: "duplicate") }

        let folder = FileManager.default.temporaryDirectory
            .appending(path: "Somewhere-youtube-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: folder) }
        let video = try await youtube.download(url, in: folder)
        let title = (video.title ?? fields["title"]?.string ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let item = Item(type: .video, title: String(title.prefix(Self.maxTitleLength)), source: source(url))
        let created = try await store.create(item, original: video.file, matchingExisting: matches)
        return saved(created, as: created.id == item.id ? "saved" : "duplicate")
    }

    private func finishLink(_ current: Incoming) async throws -> JSONValue {
        guard let url = current.pageURL else { throw Failure.invalid }
        if var existing = try store.allItems().first(where: { $0.type == .link && $0.source.url.map(Self.isSame(url)) == true }) {
            // Saved before Somewhere kept them, or from a link to the page.
            if existing.details == nil, let details = current.details {
                existing = try store.edit(itemID: existing.id) { if $0.details == nil { $0.details = details } }
            }
            return saved(existing, as: "duplicate")
        }
        var item = Item(type: .link, title: current.title, source: source(url))
        item.details = current.details
        // A picture that can't be read is only a link without one.
        let lead = current.files[.original].flatMap { self.picture(in: $0) }
        let icon = current.files[.icon].flatMap { lead == nil ? self.picture(in: $0) : nil }
        let created = try await store.create(item, original: lead, icon: icon)
        // A link to a page that wasn't open, so the extension knew nothing about it. Somewhere reads it now,
        // since Chrome ends this process soon after the answer.
        guard current.files.isEmpty, !SaveNotifier.isRunningTests else { return saved(created, as: "saved") }
        await Self.read(created, in: store)
        return saved((try? store.item(id: created.id)) ?? created, as: "saved")
    }

    /// Gives up after a while, leaving the link as it is, so the card isn't kept waiting.
    private static func read(_ item: Item, in store: LibraryStore) async {
        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                do {
                    try await LinkReader().fill(item, in: store)
                } catch {
                    logger.info("Could not read a link's page: \(error)")
                }
            }
            group.addTask { try? await Task.sleep(for: linkReadingTime) }
            await group.next()
            group.cancelAll()
        }
    }

    private func finishQuote(_ current: Incoming) async throws -> JSONValue {
        guard !current.text.isEmpty else { throw Failure.invalid }
        // The same words on another page are another quote.
        let isSamePage = { (url: URL?) in current.pageURL.map { page in url.map(Self.isSame(page)) == true } ?? (url == nil) }
        if let existing = try store.allItems().first(where: { $0.type == .quote && $0.text == current.text && isSamePage($0.source.url) }) {
            return saved(existing, as: "duplicate")
        }
        let item = Item(type: .quote, title: current.title, text: current.text, source: source(current.pageURL))
        return saved(try await store.create(item), as: "saved")
    }

    /// What the page says it is. Kept small, since it comes from any web page.
    private static func details(_ fields: [String: JSONValue]) -> LinkDetails? {
        let blocks = (fields["structuredData"]?.array ?? []).prefix(20).compactMap { $0.string.map { String($0.prefix(200_000)) } }
        var meta: [String: String] = [:]
        for (name, value) in (fields["meta"]?.object ?? [:]).prefix(50) {
            if let text = value.string { meta[name.lowercased()] = String(text.prefix(500)) }
        }
        guard !blocks.isEmpty || !meta.isEmpty else { return nil }
        return LinkDetails.read(structuredData: blocks, meta: meta)
    }

    /// Its photos or video are kept whatever they are, as long as Somewhere can show them. A post that can't
    /// be read is saved by the extension as a link instead.
    private func finishPost(_ current: Incoming) async throws -> JSONValue {
        guard let url = current.pageURL, let post = current.post else { throw Failure.invalid }
        if let existing = try store.allItems().first(where: { $0.type == .post && $0.source.url.map(Self.isSame(url)) == true }) {
            return saved(existing, as: "duplicate")
        }
        var media: [URL] = []
        for file in [current.files[.original]].compactMap({ $0 }) + current.extras {
            if let failure = file.failure, failure != .tooLarge { throw failure }
            guard file.failure == nil, file.byteCount > 0,
                  let candidate = plan(for: file.url, pageURL: nil), [.image, .gif, .video].contains(candidate.item.type),
                  case .file(_, let fileExtension)? = candidate.original else { continue }
            let named = file.url.appendingPathExtension(fileExtension)
            try FileManager.default.moveItem(at: file.url, to: named)
            media.append(named)
        }
        guard !current.text.isEmpty || !media.isEmpty else { throw Failure.invalid }
        var item = Item(type: .post, title: current.title, text: current.text.isEmpty ? nil : current.text, source: source(url))
        item.post = post
        let cover = current.files[.cover].flatMap { picture(in: $0) }
        return saved(try await store.create(item, original: media.first, cover: cover, extras: Array(media.dropFirst())), as: "saved")
    }

    /// ISO 8601, with or without fractions of a second, as JavaScript writes it.
    static func date(_ text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: text)
    }

    private static func post(_ value: JSONValue?) -> PostDetails? {
        guard let fields = value?.object, let site = fields["site"]?.string, !site.isEmpty else { return nil }
        let handle = fields["handle"]?.string.map { String($0.prefix(maxTitleLength)) }
        let date = fields["postedAt"]?.string.flatMap(Self.date)
            ?? fields["postedAt"]?.number.map { Date(timeIntervalSince1970: $0 / 1000) }
        return PostDetails(site: String(site.prefix(40)), handle: handle?.isEmpty == true ? nil : handle, postedAt: date?.wholeSeconds)
    }

    private func finishColour(_ current: Incoming) async throws -> JSONValue {
        guard let hex = PasteboardImport.hexColour(current.text) else { throw Failure.invalid }
        if let existing = try store.allItems().first(where: { $0.type == .colour && $0.text == hex }) {
            return saved(existing, as: "duplicate")
        }
        // Called by its code, not by the page it was picked from.
        var item = Item(type: .colour, title: "", text: hex, source: source(current.pageURL))
        item.palette = [hex]
        return saved(try await store.create(item), as: "saved")
    }

    /// Two addresses of the same page, whichever part of it they point to.
    private static func isSame(_ url: URL) -> (URL) -> Bool {
        func page(_ url: URL) -> String {
            let address = url.absoluteString
            // Some sites keep their pages after the "#", as in "#/settings".
            guard let fragment = url.fragment(percentEncoded: true), !fragment.hasPrefix("/"), !fragment.hasPrefix("!") else { return address }
            return String(address.dropLast(fragment.count + 1))
        }
        let wanted = page(url)
        return { page($0) == wanted }
    }

    private func source(_ url: URL?) -> ItemSource {
        var source = Screenshot.makeItem(source: browser, ownBundleID: Bundle.main.bundleIdentifier).source
        source.url = url
        return source
    }

    /// The item a file would become, by the same rules as a drop.
    private func plan(for file: URL, pageURL: URL?) -> ImportCandidate? {
        var contents = PasteboardContents(files: [DroppedFile(url: file, isPromised: true)], webURL: pageURL)
        contents = PasteboardReader.prepared(contents)
        return PasteboardImport.plan(
            for: contents, destination: .inbox, sourceApp: browser, ownBundleID: Bundle.main.bundleIdentifier
        ).candidates.first
    }

    /// The file under a name that says what it is, or `nil` when it isn't a picture.
    private func picture(in file: IncomingFile) -> URL? {
        guard file.failure == nil, file.byteCount > 0,
              let candidate = plan(for: file.url, pageURL: nil), [.image, .gif].contains(candidate.item.type),
              case .file(_, let fileExtension)? = candidate.original else { return nil }
        let named = file.url.appendingPathExtension(fileExtension)
        do {
            try FileManager.default.moveItem(at: file.url, to: named)
            return named
        } catch {
            return nil
        }
    }

    private func saved(_ item: Item, as type: String) -> JSONValue {
        var fields: [String: JSONValue] = [
            "type": .string(type), "id": .string(item.id.uuidString), "title": .string(item.displayTitle), "tags": .strings(item.tags),
        ]
        if let thumbnail = thumbnail(for: item) { fields["thumbnail"] = .string(thumbnail) }
        if item.type == .colour, let hex = item.text { fields["colour"] = .string(hex) }
        return .object(fields)
    }

    /// Small enough to send back, as an address the card can show directly.
    private func thumbnail(for item: Item) -> String? {
        guard let image = ThumbnailCache.decode(store.thumbnailURL(for: item.id), maxPixelSize: Self.thumbnailPixelSize) else { return nil }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return "data:image/jpeg;base64,\((data as Data).base64EncodedString())"
    }

    // MARK: - Tags and note

    private func allTags(limit: Int = maxTags) throws -> [String] {
        Tags.counts(in: try store.allItems()).prefix(limit).map(\.name)
    }

    private static func note(_ text: String) -> String? {
        let note = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxNoteLength))
        return note.isEmpty ? nil : note
    }

    private func edit(_ fields: [String: JSONValue], _ change: (inout Item) -> Void) throws -> JSONValue {
        guard let id = fields["id"]?.string.flatMap(UUID.init(uuidString:)) else { throw Failure.invalid }
        // The card gives up waiting and says so, so a change that was held up mustn't be made after all.
        let deadline = fields["deadline"]?.number.map { Date(timeIntervalSince1970: $0 / 1000) } ?? .distantFuture
        var isLate = false
        let item = try store.edit(itemID: id) {
            isLate = Date.now > deadline
            if !isLate { change(&$0) }
        }
        guard !isLate else { throw Failure.library }
        return ["type": "edited", "tags": .strings(item.tags)]
    }
}

extension LibraryStore {
    /// The item that already has exactly this file, leaving out the Trash. Sizes are compared first,
    /// so hardly any file is opened.
    func item(withOriginal file: URL, fileExtension: String) -> Item? {
        let fileManager = FileManager.default
        func size(_ url: URL) -> Int? { (try? fileManager.attributesOfItem(atPath: url.path))?[.size] as? Int }
        guard let wanted = size(file), let ids = try? subfolderIDs(of: itemsURL) else { return nil }
        // The same picture can have been saved under either name.
        let ext = fileExtension.lowercased()
        let extensions = ["jpg", "jpeg"].contains(ext) ? ["jpg", "jpeg"] : [ext]
        for id in ids {
            for ext in extensions {
                let original = folderURL(for: id).appending(path: "original.\(ext)", directoryHint: .notDirectory)
                guard size(original) == wanted, fileManager.contentsEqual(atPath: original.path, andPath: file.path) else { continue }
                // A link's original is its page's picture, not something saved in its own right.
                if let item = try? item(id: id), !item.isTrashed, item.type != .link { return item }
            }
        }
        return nil
    }
}
