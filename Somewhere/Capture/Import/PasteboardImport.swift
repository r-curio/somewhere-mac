import Foundation
import ImageIO
import UniformTypeIdentifiers

/// What a drop or paste carried, read off the pasteboard by `PasteboardReader`.
/// Plain values only, so turning it into items can be tested without a pasteboard.
struct PasteboardContents: Equatable, Sendable {
    /// Files on disk: dragged from Finder, copied in Finder, or promised by the app the
    /// drag came from (a browser or Photos) and written to a temporary folder.
    var files: [DroppedFile] = []
    /// Picture bytes with no file, as when a picture is copied in a browser or Preview.
    var image: DroppedImage?
    /// A web address that came along, such as the page or picture a browser drag came from.
    var webURL: URL?
    /// The title a browser gives that address, when it gives one.
    var webURLTitle: String?
    var text: String?
}

extension PasteboardContents {
    /// See `PasteboardReader.words(on:isDrop:)`.
    func words(isDrop: Bool) -> String? {
        // Whole, spaces and all, since they can land in the middle of a sentence.
        guard files.isEmpty, let text else { return nil }
        // A copied line break is still something to put in a note.
        if text.trimmed.isEmpty { return image == nil && webURL == nil && !text.isEmpty ? text : nil }
        if isDrop, webURL != nil { return nil }
        // A picture copied in a browser can bring its address. Cells and rich text bring a picture of the words.
        if image != nil, PasteboardImport.webAddress(in: text.trimmed) != nil { return nil }
        return text
    }
}

struct DroppedFile: Equatable, Sendable {
    var url: URL
    var byteCount: Int64 = 0
    /// What the file is, from the file system or its contents. When `nil`, the extension decides.
    var contentType: UTType?
    /// True when the source app wrote the file for this drop (a file promise), as browsers
    /// do for pictures. Such a file came from `webURL`; a file from Finder did not.
    var isPromised = false
}

struct DroppedImage: Equatable, Sendable {
    var data: Data
    var type: UTType
}

/// Where a drop or paste is saved.
enum ImportDestination: Equatable, Sendable {
    case inbox
    case space(UUID)
}

/// What to copy into the new item's folder.
enum ImportOriginal: Equatable, Sendable {
    /// A file to copy. `fileExtension` is the one the original is saved with, which can differ
    /// from the file's own when it had none.
    case file(URL, fileExtension: String)
    case data(Data, fileExtension: String)
}

/// One item to save, with its original.
struct ImportCandidate: Equatable, Sendable {
    var item: Item
    var original: ImportOriginal?
}

/// Something Somewhere won't save, and why.
enum ImportRefusal: Equatable, Sendable {
    case unsupported(name: String)
    /// `name` is `nil` for a picture with no file name.
    case tooLarge(name: String?)
    case nothingToSave
}

struct ImportPlan: Equatable, Sendable {
    var candidates: [ImportCandidate] = []
    var refusals: [ImportRefusal] = []

    /// The same plan, with what the user typed kept as each item's note. A text file becomes a note
    /// itself, which has no other, so there the words go above its own.
    func adding(note: String?) -> ImportPlan {
        guard let note = note?.trimmed, !note.isEmpty else { return self }
        var plan = self
        for index in plan.candidates.indices {
            if plan.candidates[index].item.type == .note {
                plan.candidates[index].item.text = [note, plan.candidates[index].item.text ?? ""].joined(separator: "\n\n")
            } else {
                plan.candidates[index].item.note = note
            }
        }
        return plan
    }
}

/// Turns what was dropped or pasted into items, following the same rules wherever it lands.
enum PasteboardImport {
    /// Pictures, GIFs, PDFs and text files are capped at about 100 MB. Videos have no limit.
    static let maxByteCount: Int64 = 100_000_000

    static func plan(
        for contents: PasteboardContents,
        destination: ImportDestination,
        sourceApp: FrontmostApp?,
        ownBundleID: String?,
        now: Date = .now
    ) -> ImportPlan {
        let webURL = contents.webURL.flatMap(webAddress)
        // The same rule as screenshots: Somewhere itself is never recorded as the source.
        let app = Screenshot.makeItem(source: sourceApp, ownBundleID: ownBundleID).source

        func item(_ type: ItemType, title: String = "", text: String? = nil, url: URL? = nil) -> Item {
            var source = app
            source.url = url
            return Item(
                type: type,
                title: title,
                text: text,
                spaceIDs: destination.spaceIDs,
                inInbox: destination == .inbox,
                source: source,
                createdAt: now
            )
        }

        var plan = ImportPlan()

        if !contents.files.isEmpty {
            for file in contents.files {
                let name = file.url.lastPathComponent
                let url = file.isPromised ? webURL : nil
                let fileType = file.contentType ?? UTType(filenameExtension: file.url.pathExtension)
                let ownExtension = file.url.pathExtension
                // macOS calls a compressed SVG an SVG too, but nothing here can open one.
                let fileKind = ownExtension.lowercased() == "svgz" ? nil : fileType.flatMap(kind)
                guard fileKind == .picture(.video) || file.byteCount <= maxByteCount else {
                    plan.refusals.append(.tooLarge(name: name))
                    continue
                }
                switch fileKind {
                case .picture(let type):
                    // An SVG can come as .xml, and is only drawn when its name says what it is.
                    let fileExtension = ownExtension.isEmpty || fileType == .svg ? fileType?.preferredFilenameExtension ?? "" : ownExtension
                    plan.candidates.append(ImportCandidate(
                        // Pictures are known by how they look, but a document by its name.
                        item: item(type, title: type == .pdf ? file.url.deletingPathExtension().lastPathComponent : "", url: url),
                        original: .file(file.url, fileExtension: fileExtension)
                    ))
                case .text:
                    guard let text = try? String(contentsOf: file.url, encoding: .utf8), !text.trimmed.isEmpty else {
                        plan.refusals.append(.unsupported(name: name))
                        continue
                    }
                    plan.candidates.append(ImportCandidate(item: item(.note, text: text.trimmed, url: url), original: nil))
                case nil:
                    plan.refusals.append(.unsupported(name: name))
                }
            }
            return plan
        }

        if let image = contents.image {
            guard Int64(image.data.count) <= maxByteCount else {
                plan.refusals.append(.tooLarge(name: nil))
                return plan
            }
            guard let type = pictureType(for: image.type), type != .video, type != .pdf else {
                plan.refusals.append(.nothingToSave)
                return plan
            }
            let fileExtension = image.type.preferredFilenameExtension ?? "png"
            plan.candidates.append(ImportCandidate(
                item: item(type, url: webURL),
                original: .data(image.data, fileExtension: fileExtension)
            ))
            return plan
        }

        if let webURL {
            let title = contents.webURLTitle?.trimmed ?? ""
            plan.candidates.append(ImportCandidate(item: item(.link, title: title, url: webURL), original: nil))
            return plan
        }

        if let text = contents.text?.trimmed, !text.isEmpty {
            if let url = webAddress(in: text) {
                plan.candidates.append(ImportCandidate(item: item(.link, url: url), original: nil))
            } else if let hex = hexColour(text) {
                var swatch = item(.colour, text: hex)
                swatch.palette = [hex]
                plan.candidates.append(ImportCandidate(item: swatch, original: nil))
            } else {
                plan.candidates.append(ImportCandidate(item: item(.note, text: text), original: nil))
            }
            return plan
        }

        plan.refusals.append(.nothingToSave)
        return plan
    }

    /// "#A4502B" for a hex code such as "#a4502b" or "#A52", else `nil`. The "#" is needed, since
    /// words like "facade" are hex too.
    static func hexColour(_ text: String) -> String? {
        guard text.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("#") else { return nil }
        return HexColour.parse(text)
    }

    // MARK: - Types

    private enum FileKind: Equatable {
        case picture(ItemType)
        case text
    }

    private static func kind(of type: UTType) -> FileKind? {
        if let pictureType = pictureType(for: type) { return .picture(pictureType) }
        if type.conforms(to: .plainText) { return .text }
        return nil
    }

    /// The item type for a picture, video or PDF, or `nil` when Somewhere can't show it. Pictures must
    /// be a format ImageIO reads, or an SVG, so every saved picture gets a card.
    static func pictureType(for type: UTType) -> ItemType? {
        if type.conforms(to: .gif) { return .gif }
        if type.conforms(to: .svg) { return .image }
        if type.conforms(to: .pdf) { return .pdf }
        if type.conforms(to: .image) {
            let readable = CGImageSourceCopyTypeIdentifiers() as? [String] ?? []
            return readable.contains(type.identifier) ? .image : nil
        }
        if type.conforms(to: .movie) { return .video }
        return nil
    }

    /// The address when that is all `text` is.
    static func webAddress(in text: String) -> URL? {
        guard !text.contains(where: \.isWhitespace) else { return nil }
        return URL(string: text).flatMap(webAddress)
    }

    static func webAddress(_ url: URL) -> URL? {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https", url.host() != nil else {
            return nil
        }
        return url
    }
}

extension ImportDestination {
    var spaceIDs: [UUID] {
        switch self {
        case .inbox: []
        case .space(let id): [id]
        }
    }
}

/// What the confirmation says after a drop or paste.
enum ImportFeedback: Equatable, Sendable {
    case saved
    case message(String)

    init(plan: ImportPlan) {
        guard !plan.refusals.isEmpty else {
            self = .saved
            return
        }
        let saved = plan.candidates.count
        switch (saved, plan.refusals.count) {
        case (0, 1):
            self = .message(plan.refusals[0].message)
        case (0, _):
            self = .message(String(localized: "Somewhere can’t save these files"))
        case (_, 1):
            self = .message(String(localized: "Saved \(saved), couldn’t save \(plan.refusals[0].shortName)"))
        case (_, let refused):
            self = .message(String(localized: "Saved \(saved), couldn’t save \(refused) files"))
        }
    }
}

extension ImportRefusal {
    /// How the refused thing is named after "couldn’t save".
    var shortName: String {
        switch self {
        case .unsupported(let name), .tooLarge(let name?): "“\(name)”"
        case .tooLarge(nil): String(localized: "this picture")
        case .nothingToSave: String(localized: "the rest")
        }
    }

    var message: String {
        switch self {
        case .unsupported(let name):
            String(localized: "Somewhere can’t save “\(name)”")
        case .tooLarge(let name?):
            String(localized: "“\(name)” is over 100 MB")
        case .tooLarge(nil):
            String(localized: "This picture is over 100 MB")
        case .nothingToSave:
            String(localized: "Somewhere can’t save this")
        }
    }
}

private extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
