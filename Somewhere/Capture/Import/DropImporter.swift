import AppKit
import ImageIO
import OSLog
import UniformTypeIdentifiers

/// Reads drops and pastes off an `NSPasteboard`.
@MainActor
enum PasteboardReader {
    /// The types the menu bar icon and the library window accept.
    static let acceptedTypes: [NSPasteboard.PasteboardType] =
        [.fileURL, .URL, .string, .tiff, .png]
        + imageTypes.map { NSPasteboard.PasteboardType($0.identifier) }
        + NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) }

    /// Picture formats, best first. TIFF is last: browsers and Preview add it alongside a better format.
    private static let imageTypes: [UTType] = [.gif, .svg, .png, .jpeg, .heic, .webP, .tiff]

    /// The bundle id of the app that wrote the pasteboard, which some apps declare.
    /// See nspasteboard.org.
    private static let sourceType = NSPasteboard.PasteboardType("org.nspasteboard.source")

    static func canRead(_ pasteboard: NSPasteboard) -> Bool {
        pasteboard.availableType(from: acceptedTypes) != nil
    }

    /// Everything on the pasteboard except promised files, read at once: a drag pasteboard
    /// can change as soon as the drop is over. Only the raw values are read here; anything
    /// slow happens later, off the main thread, in `prepared(_:)`.
    static func read(_ pasteboard: NSPasteboard) -> PasteboardContents {
        var contents = PasteboardContents()

        let fileURLs = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        // Finder can hand over file reference URLs (file:///.file/id=…), which have no name or extension.
        contents.files = fileURLs.map { DroppedFile(url: ($0 as NSURL).filePathURL ?? $0) }

        let urls = pasteboard.readObjects(forClasses: [NSURL.self]) as? [URL] ?? []
        contents.webURL = urls.first { !$0.isFileURL }
        contents.webURLTitle = pasteboard.string(forType: NSPasteboard.PasteboardType("public.url-name"))

        for type in imageTypes {
            if let data = pasteboard.data(forType: NSPasteboard.PasteboardType(type.identifier)) {
                contents.image = DroppedImage(data: data, type: type)
                break
            }
        }

        contents.text = pasteboard.string(forType: .string)
        return contents
    }

    /// The app the content came from: the one the pasteboard names, else the app in front.
    /// During a drop that is the app dragged from. During ⌘V it is Somewhere, which is never
    /// recorded, so a paste has a source only when the copying app declared itself.
    static func sourceApp(of pasteboard: NSPasteboard) -> FrontmostApp? {
        declaredSourceApp(of: pasteboard) ?? NSWorkspace.shared.frontmostApplication.map {
            FrontmostApp(name: $0.localizedName, bundleID: $0.bundleIdentifier)
        }
    }

    /// The app the pasteboard names, if any.
    static func declaredSourceApp(of pasteboard: NSPasteboard) -> FrontmostApp? {
        guard let bundleID = pasteboard.string(forType: sourceType), !bundleID.isEmpty else { return nil }
        let name = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
            .map { FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "") }
        return FrontmostApp(name: name, bundleID: bundleID)
    }

    /// The words to put in the capture panel's field, or `nil` when the pasteboard holds something to
    /// save as it is. A dropped link is saved, with the title it brings. A pasted one goes in the field.
    static func words(on pasteboard: NSPasteboard, isDrop: Bool) -> String? {
        if isDrop, pasteboard.availableType(from: NSFilePromiseReceiver.readableDraggedTypes.map { .init($0) }) != nil { return nil }
        return read(pasteboard).words(isDrop: isDrop)
    }

    /// Fills in what `read(_:)` left for later: each file's size and type, and TIFF pictures as PNG.
    nonisolated static func prepared(_ contents: PasteboardContents) -> PasteboardContents {
        var contents = contents
        contents.files = contents.files.map(inspected)
        if let image = contents.image, image.type == .tiff {
            contents.image = pngData(fromTIFF: image.data)
        }
        return contents
    }

    /// Asks the drag's source app to write its promised files into `folder`. Must be called
    /// while the drop is being performed. The result finishes when every file has arrived or failed.
    static func receivePromisedFiles(from pasteboard: NSPasteboard, into folder: URL) -> PromisedFiles? {
        let receivers = pasteboard.readObjects(forClasses: [NSFilePromiseReceiver.self]) as? [NSFilePromiseReceiver] ?? []
        guard !receivers.isEmpty else { return nil }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let queue = OperationQueue()
        let collector = PromisedFiles(expected: receivers.reduce(0) { $0 + max($1.fileTypes.count, 1) })
        for receiver in receivers {
            // `@Sendable` because it is called on the queue. Without it Swift takes it for main actor
            // code, like the rest of this type, and stops the app.
            receiver.receivePromisedFiles(atDestination: folder, options: [:], operationQueue: queue) { @Sendable url, error in
                collector.add(error == nil ? url : nil)
            }
        }
        return collector
    }

    /// A file's size, and its type from its contents where the name doesn't say: browsers can
    /// write promised pictures with no extension, which macOS then types as plain data.
    nonisolated static func inspected(_ file: DroppedFile) -> DroppedFile {
        var file = file
        let values = try? file.url.resourceValues(forKeys: [.fileSizeKey, .contentTypeKey])
        file.byteCount = Int64(values?.fileSize ?? 0)
        var type = values?.contentType ?? UTType(filenameExtension: file.url.pathExtension)
        let isKnown = type.map { PasteboardImport.pictureType(for: $0) != nil || $0.conforms(to: .plainText) } ?? false
        if !isKnown, let sniffed = FileSniffer.type(of: file.url) { type = sniffed }
        file.contentType = type
        return file
    }

    /// TIFF copies are large and uncompressed, so they are kept as PNG.
    nonisolated private static func pngData(fromTIFF data: Data) -> DroppedImage? {
        guard
            let source = CGImageSourceCreateWithData(data as CFData, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { return nil }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.png.identifier as CFString, 1, nil) else {
            return nil
        }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil)
        CGImageDestinationAddImage(destination, image, properties)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return DroppedImage(data: output as Data, type: .png)
    }
}

/// Files a drag's source app promised, arriving on a background queue.
final class PromisedFiles: @unchecked Sendable {
    private let lock = NSLock()
    private var expected: Int
    private var urls: [URL] = []
    private var continuation: CheckedContinuation<[URL], Never>?
    private var timeout: Task<Void, Never>?

    init(expected: Int) {
        self.expected = expected
    }

    func add(_ url: URL?) {
        lock.lock()
        if let url { urls.append(url) }
        expected -= 1
        let finish = expected <= 0 ? takeContinuation() : nil
        let urls = self.urls
        lock.unlock()
        finish?.resume(returning: urls)
    }

    /// The files that arrived, once all have or `timeout` passes. Sizes and types are
    /// filled in by `PasteboardReader.prepared(_:)`.
    func files(timeout: Duration = .seconds(30)) async -> [DroppedFile] {
        await urls(timeout: timeout).map { DroppedFile(url: $0, isPromised: true) }
    }

    private func urls(timeout: Duration) async -> [URL] {
        await withCheckedContinuation { continuation in
            lock.lock()
            if expected <= 0 {
                lock.unlock()
                continuation.resume(returning: urls)
                return
            }
            self.continuation = continuation
            self.timeout = Task {
                try? await Task.sleep(for: timeout)
                guard !Task.isCancelled else { return }
                self.expire()
            }
            lock.unlock()
        }
    }

    /// Gives up waiting for files that haven't arrived.
    private func expire() {
        lock.lock()
        let finish = takeContinuation()
        let urls = self.urls
        lock.unlock()
        finish?.resume(returning: urls)
    }

    /// Call with the lock held. Also stops the timeout, which has nothing left to wait for.
    private func takeContinuation() -> CheckedContinuation<[URL], Never>? {
        defer {
            continuation = nil
            timeout?.cancel()
            timeout = nil
        }
        return continuation
    }
}

/// Saves drops and pastes, from the menu bar icon or the library window, and confirms with a notification.
@MainActor
enum DropImporter {
    private static let logger = Logger(subsystem: "com.rcurio.Nen", category: "Import")

    /// Where a drop or paste is going, as the confirmation names it.
    struct Target {
        var destination: ImportDestination
        /// The Space's name, for the confirmation. Ignored for the Inbox.
        var spaceName: String?
        /// The library to save into. `nil` means the default library.
        var store: LibraryStore?

        static let inbox = Target(destination: .inbox)
    }

    /// Call from `performDragOperation` (`acceptsPromises: true`) or a paste. Reads the pasteboard
    /// straight away, then works out and saves the items off the main thread.
    static func importContents(of pasteboard: NSPasteboard, to target: Target, acceptsPromises: Bool) {
        importContents(of: pasteboard, to: target, acceptsPromises: acceptsPromises, from: PasteboardReader.sourceApp(of: pasteboard))
    }

    /// `note` is what the user typed to go with it. The result is whether anything was saved.
    @discardableResult
    static func importContents(
        of pasteboard: NSPasteboard, to target: Target, acceptsPromises: Bool, from sourceApp: FrontmostApp?, note: String? = nil
    ) -> Task<Bool, Never> {
        var contents = PasteboardReader.read(pasteboard)
        let promiseFolder = FileManager.default.temporaryDirectory
            .appending(path: "Somewhere-drop-\(UUID().uuidString)", directoryHint: .isDirectory)
        // Promises are asked for now, while the drop is still being performed.
        let promised = contents.files.isEmpty && acceptsPromises
            ? PasteboardReader.receivePromisedFiles(from: pasteboard, into: promiseFolder)
            : nil

        return Task {
            defer { try? FileManager.default.removeItem(at: promiseFolder) }
            if let promised {
                contents.files = await promised.files()
            }
            return await save(contents, from: sourceApp, to: target, note: note)
        }
    }

    /// Saves words by the same rules as pasted ones: an address is a link, a hex code a colour and the rest a note.
    static func importText(_ text: String, from sourceApp: FrontmostApp?, to target: Target) -> Task<Bool, Never> {
        Task { await save(PasteboardContents(text: text), from: sourceApp, to: target) }
    }

    /// Saves files the user chose, by the same rules as files dropped from Finder.
    static func importFiles(_ urls: [URL], to target: Target) {
        guard !urls.isEmpty else { return }
        let contents = PasteboardContents(files: urls.map { DroppedFile(url: $0) })
        Task { await save(contents, from: nil, to: target) }
    }

    @discardableResult
    private static func save(
        _ contents: PasteboardContents, from sourceApp: FrontmostApp?, to target: Target, note: String? = nil
    ) async -> Bool {
        let ownBundleID = Bundle.main.bundleIdentifier
        let destination = target.destination
        let plan = await Task.detached(priority: .userInitiated) {
            PasteboardImport.plan(
                for: PasteboardReader.prepared(contents),
                destination: destination,
                sourceApp: sourceApp,
                ownBundleID: ownBundleID
            ).adding(note: note)
        }.value
        return await save(plan, to: target)
    }

    private static func save(_ plan: ImportPlan, to target: Target) async -> Bool {
        let store: LibraryStore
        do {
            store = try target.store ?? LibraryStore(rootURL: LibraryStore.currentRootURL())
        } catch {
            logger.error("Could not open the library: \(error)")
            CapturePanels.showMessage(String(localized: "Couldn’t save that"))
            return false
        }

        var saved: [Item] = []
        for candidate in plan.candidates {
            do {
                let item = try await write(candidate, to: store)
                saved.append(item)
                if item.type == .link, !SaveNotifier.isRunningTests { LinkReader.fill(item, in: store) }
            } catch {
                logger.error("Could not save a dropped item: \(error)")
            }
        }

        switch ImportFeedback(plan: plan) {
        case .message(let message):
            CapturePanels.showMessage(message)
        case .saved where saved.isEmpty:
            CapturePanels.showMessage(String(localized: "Couldn’t save that"))
        case .saved:
            let place: SavedPlace = switch target.destination {
            case .inbox: .inbox
            case .space: .space(target.spaceName ?? "")
            }
            let thumbnail = saved.lazy.compactMap { thumbnailImage(for: $0, in: store) }.first
            CapturePanels.showSaved(thumbnail: thumbnail, place: place)
        }
        return !saved.isEmpty
    }

    /// Also used for saves from the browser.
    nonisolated static func write(_ candidate: ImportCandidate, cover: URL? = nil, to store: LibraryStore) async throws -> Item {
        let fileManager = FileManager.default
        switch candidate.original {
        case nil:
            return try await store.create(candidate.item)
        case .file(let url, let fileExtension) where url.pathExtension.lowercased() == fileExtension.lowercased():
            return try await store.create(candidate.item, original: url, cover: cover)
        case .file(let url, let fileExtension):
            // The store names the original by its extension, and thumbnails go by it too.
            let folder = fileManager.temporaryDirectory.appending(path: "Somewhere-\(candidate.item.id.uuidString)", directoryHint: .isDirectory)
            try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
            defer { try? fileManager.removeItem(at: folder) }
            let named = folder.appending(path: "original.\(fileExtension)", directoryHint: .notDirectory)
            try fileManager.copyItem(at: url, to: named)
            return try await store.create(candidate.item, original: named, cover: cover)
        case .data(let data, let fileExtension):
            let temporary = fileManager.temporaryDirectory
                .appending(path: "Somewhere-\(candidate.item.id.uuidString).\(fileExtension)", directoryHint: .notDirectory)
            defer { try? fileManager.removeItem(at: temporary) }
            try data.write(to: temporary)
            return try await store.create(candidate.item, original: temporary)
        }
    }

    static func thumbnailImage(for item: Item, in store: LibraryStore) -> CGImage? {
        let url = store.thumbnailURL(for: item.id)
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }
}
