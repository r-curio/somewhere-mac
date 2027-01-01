import Foundation
import os

/// Reads and writes the library folder. The layout is described in `docs/library-format.md`:
///
///     <root>/
///       Items/<item id>/original.<ext>   the saved file, written once
///       Items/<item id>/thumbnail.jpg    made from the original
///       Items/<item id>/icon.png         a link's site icon, when it has no picture
///       Items/<item id>/item.json        the sidecar, the only file edits touch
///       Spaces/<space id>.json           one file per Space
///
/// An edit writes one small file, so two Macs editing different items or different Spaces
/// rarely write the same one. Moving and deleting Spaces sometimes writes a few Space files.
struct LibraryStore: Sendable {
    let rootURL: URL
    var itemMigrator: SchemaMigrator
    var spaceMigrator: SchemaMigrator
    private let cache: ItemCache

    static let sidecarFilename = "item.json"
    static let thumbnailFilename = "thumbnail.jpg"
    static let iconFilename = "icon.png"

    private static let logger = Logger(subsystem: "com.rcurio.Nen", category: "Library")
    /// Held while an edit reads, changes and writes a sidecar, and while an item is removed, so an
    /// edit under way can't write an item back after it has gone.
    private static let editLock = NSLock()

    /// Holds `editLock`, and a lock on the library folder itself: a save from the browser runs in a
    /// process of its own, and could otherwise write over an edit made in the app at the same moment.
    private func locked<T>(_ work: () throws -> T) rethrows -> T {
        try Self.editLock.withLock {
            let folder = open(rootURL.path, O_RDONLY)
            defer { if folder >= 0 { close(folder) } }
            if folder >= 0 { while flock(folder, LOCK_EX) != 0, errno == EINTR {} }
            return try work()
        }
    }

    /// `savedItemsURL` is where to keep a copy of the sidecars, outside the library, so that the next process
    /// doesn't have to open each one. See `ItemCache`.
    init(rootURL: URL, savedItemsURL: URL? = nil, itemMigrator: SchemaMigrator = .items, spaceMigrator: SchemaMigrator = .spaces) {
        self.rootURL = rootURL
        cache = ItemCache(savedAt: savedItemsURL)
        self.itemMigrator = itemMigrator
        self.spaceMigrator = spaceMigrator
    }

    /// `~/Library/Application Support/Nen/Library`. Keep this path so upgrades open the same library.
    static func defaultRootURL() throws -> URL {
        try FileManager.default
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appending(path: "Nen/Library", directoryHint: .isDirectory)
    }

    // MARK: - Layout

    var itemsURL: URL { rootURL.appending(path: "Items", directoryHint: .isDirectory) }
    var spacesURL: URL { rootURL.appending(path: "Spaces", directoryHint: .isDirectory) }

    func folderURL(for itemID: UUID) -> URL {
        itemsURL.appending(path: itemID.uuidString, directoryHint: .isDirectory)
    }

    func sidecarURL(for itemID: UUID) -> URL {
        folderURL(for: itemID).appending(path: Self.sidecarFilename, directoryHint: .notDirectory)
    }

    func thumbnailURL(for itemID: UUID) -> URL {
        folderURL(for: itemID).appending(path: Self.thumbnailFilename, directoryHint: .notDirectory)
    }

    func iconURL(for itemID: UUID) -> URL {
        folderURL(for: itemID).appending(path: Self.iconFilename, directoryHint: .notDirectory)
    }

    func originalURL(for item: Item) -> URL? {
        item.originalFilename.map { folderURL(for: item.id).appending(path: $0, directoryHint: .notDirectory) }
    }

    /// The original, then the extra files, in order.
    func fileURLs(for item: Item) -> [URL] {
        ([item.originalFilename].compactMap { $0 } + (item.extraFilenames ?? []))
            .map { folderURL(for: item.id).appending(path: $0, directoryHint: .notDirectory) }
    }

    func spaceURL(for spaceID: UUID) -> URL {
        spacesURL.appending(path: "\(spaceID.uuidString).json", directoryHint: .notDirectory)
    }

    // MARK: - Items

    /// Saves a new item. If `original` is given, it is copied into the item's folder
    /// and a thumbnail and colour palette are made from it when it is an image, GIF, video or PDF.
    /// `cover` is a picture to use when none can be made, as for videos macOS can't read.
    /// `icon` is a site's icon, for a link without a picture.
    ///
    /// The sidecar is written last, so a folder without `item.json` is an unfinished
    /// save (or one still syncing) and is ignored by readers. If `matchingExisting` finds an item
    /// at publication time, return that item and discard the new files.
    @discardableResult
    func create(
        _ item: Item, original: URL? = nil, cover: URL? = nil, icon: URL? = nil, extras: [URL] = [],
        matchingExisting: ((Item) -> Bool)? = nil
    ) async throws -> Item {
        let fileManager = FileManager.default
        let folder = folderURL(for: item.id)
        guard !fileManager.fileExists(atPath: folder.path) else {
            throw LibraryError.itemAlreadyExists(item.id)
        }
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)

        do {
            var item = item
            item.originalFilename = nil
            if let original {
                let ext = original.pathExtension.lowercased()
                let filename = ext.isEmpty ? "original" : "original.\(ext)"
                let destination = folder.appending(path: filename, directoryHint: .notDirectory)
                try fileManager.copyItem(at: original, to: destination)
                item.originalFilename = filename

                if Thumbnailer.canMakeThumbnail(from: destination) {
                    do {
                        try await Thumbnailer.makeThumbnail(from: destination, to: thumbnailURL(for: item.id))
                    } catch {
                        // The item is still worth keeping; the grid falls back to the original.
                        Self.logger.error("Could not make a thumbnail for \(item.id): \(error)")
                        if let cover { try? await Thumbnailer.makeThumbnail(from: cover, to: thumbnailURL(for: item.id)) }
                    }
                    // Empty when there is no thumbnail to read; `PaletteBackfill` tries again later.
                    if item.palette.isEmpty {
                        item.palette = PaletteExtractor.palette(fromImageAt: thumbnailURL(for: item.id))
                    }
                }
            } else if let icon {
                try? Thumbnailer.makeIcon(from: icon, to: iconURL(for: item.id))
            }
            item.extraFilenames = nil
            for (index, extra) in extras.enumerated() {
                let ext = extra.pathExtension.lowercased()
                let filename = "extra-\(index + 1)" + (ext.isEmpty ? "" : ".\(ext)")
                try fileManager.copyItem(at: extra, to: folder.appending(path: filename, directoryHint: .notDirectory))
                item.extraFilenames = (item.extraFilenames ?? []) + [filename]
            }
            guard let matchingExisting else { return try write(item) }
            let result = try locked {
                if let existing = try allItems().first(where: matchingExisting) { return existing }
                return try write(item)
            }
            if result.id != item.id { try fileManager.removeItem(at: folder) }
            return result
        } catch {
            try? fileManager.removeItem(at: folder)
            throw error
        }
    }

    /// Gives a saved link what was read from its page: a title if it has none, and its lead picture or
    /// else the site's icon. A link is saved before its page is read, and this only ever adds to it.
    func fillLink(itemID: UUID, title: String, picture: URL?, icon: URL?, details: LinkDetails? = nil) async throws {
        let existing = try item(id: itemID)
        guard existing.type == .link, existing.originalFilename == nil else { return }
        var filename: String?
        if let picture {
            let name = "original.\(picture.pathExtension.lowercased())"
            let original = folderURL(for: itemID).appending(path: name, directoryHint: .notDirectory)
            do {
                try FileManager.default.copyItem(at: picture, to: original)
                try await Thumbnailer.makeThumbnail(from: original, to: thumbnailURL(for: itemID))
                filename = name
            } catch {
                try? FileManager.default.removeItem(at: original)
            }
        }
        if filename == nil, let icon { try? Thumbnailer.makeIcon(from: icon, to: iconURL(for: itemID)) }
        let palette = filename == nil ? [] : PaletteExtractor.palette(fromImageAt: thumbnailURL(for: itemID))
        try locked {
            var item = try item(id: itemID)
            if item.title.isEmpty { item.title = title }
            if item.details == nil { item.details = details }
            item.originalFilename = filename
            if item.palette.isEmpty { item.palette = palette }
            item.modifiedAt = .now
            try write(item)
        }
    }

    func item(id: UUID) throws -> Item {
        let url = sidecarURL(for: id)
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw LibraryError.itemNotFound(id)
        }
        return try item(id: id, from: Data(contentsOf: url))
    }

    private func item(id: UUID, from data: Data) throws -> Item {
        let item = try read(ItemSidecar.self, from: data, migrator: itemMigrator).value
        guard item.id == id else { throw LibraryError.idMismatch(folder: id, sidecar: item.id) }
        return item
    }

    /// Every finished item that isn't in the Trash, newest first.
    func allItems() throws -> [Item] {
        try readItems().kept
    }

    /// Every finished item, newest first, and apart from them what is in the Trash, last deleted
    /// first. An item whose sidecar can't be read is left out and reported, so one bad file never
    /// hides the whole library.
    func readItems() throws -> (kept: [Item], trashed: [Item], unreadable: [UnreadableFile]) {
        let ids = try subfolderIDs(of: itemsURL)
        let known = cache.current, saved = cache.savedSidecars()
        let read = ids.concurrentMap { readItem($0, known: known[$0], saved: saved[$0]) }
        var entries: [UUID: ItemCache.Entry] = [:]
        var opened: [UUID: ItemCache.Sidecar] = [:]
        var unreadable: [UnreadableFile] = []
        for result in read {
            switch result {
            case .item(let entry, let sidecar):
                entries[entry.item.id] = entry
                if let sidecar { opened[entry.item.id] = sidecar }
            case .unreadable(let file): unreadable.append(file)
            case .missing: break
            }
        }
        cache.replace(with: entries, opened: opened, gone: Set(known.keys).union(saved.keys).subtracting(entries.keys))
        let items = entries.values.map(\.item)
        return (
            items.filter { !$0.isTrashed }.sorted(by: Item.newestFirst),
            items.filter(\.isTrashed).sorted(by: Item.lastDeletedFirst),
            unreadable
        )
    }

    private enum ReadItem: Sendable {
        /// With its sidecar when that was opened just now.
        case item(ItemCache.Entry, opened: ItemCache.Sidecar?)
        case unreadable(UnreadableFile)
        /// An unfinished save, or one that has just gone.
        case missing
    }

    private func readItem(_ id: UUID, known: ItemCache.Entry?, saved: ItemCache.Sidecar?) -> ReadItem {
        let url = sidecarURL(for: id)
        // Taken before reading: a change that lands in between is seen as one next time.
        guard let stamp = FileStamp(of: url) else { return .missing }
        if let known, known.stamp == stamp { return .item(known, opened: nil) }
        if let saved, saved.stamp == stamp, let item = try? item(id: id, from: saved.data) {
            return .item(.init(stamp: stamp, item: item), opened: nil)
        }
        do {
            let data = try Data(contentsOf: url)
            return .item(.init(stamp: stamp, item: try item(id: id, from: data)), opened: .init(stamp: stamp, data: data))
        } catch {
            Self.logger.error("Skipping item \(id): \(error)")
            return UnreadableFile(.save, at: url, after: error).map { .unreadable($0) } ?? .missing
        }
    }

    /// What a Space shows: its own items and those of the Spaces inside it.
    func items(inSpace spaceID: UUID) throws -> [Item] {
        let shown = SpaceTree.including([spaceID], in: try allSpaces())
        return try allItems().filter { !shown.isDisjoint(with: $0.spaceIDs) }
    }

    /// Saves changes to an item's sidecar. The original, thumbnail and creation
    /// date can't be changed: they are kept as they are on disk.
    @discardableResult
    func update(_ item: Item, now: Date = .now) throws -> Item {
        let existing = try self.item(id: item.id)
        var updated = item
        updated.originalFilename = existing.originalFilename
        updated.createdAt = existing.createdAt
        updated.modifiedAt = now
        return try write(updated)
    }

    /// Changes one item, starting from what is on disk now rather than a copy read earlier,
    /// so an edit by hand and background work on the same item don't undo each other.
    /// Nothing is written when `change` leaves the item as it was.
    @discardableResult
    func edit(itemID: UUID, now: Date = .now, _ change: (inout Item) -> Void) throws -> Item {
        try locked {
            let existing = try item(id: itemID)
            var edited = existing
            change(&edited)
            return edited == existing ? existing : try update(edited, now: now)
        }
    }

    /// Marks the item as deleted. Its files stay where they are, so it can be put back as it was.
    func trash(itemID: UUID, now: Date = .now) throws {
        try edit(itemID: itemID, now: now) { $0.deletedAt = $0.deletedAt ?? now.wholeSeconds }
    }

    func putBack(itemID: UUID, now: Date = .now) throws {
        try edit(itemID: itemID, now: now) { $0.deletedAt = nil }
    }

    /// Takes an item in the Trash out of the library. Its folder goes to the macOS Trash, so there
    /// is still a way back. Returns where it went, or `nil` when there was nothing to do: the item
    /// is already gone, or was put back since the window last read it.
    @discardableResult
    func deleteForGood(itemID: UUID) throws -> URL? {
        try locked {
            guard FileManager.default.fileExists(atPath: sidecarURL(for: itemID).path) else { return nil }
            guard try item(id: itemID).isTrashed else { return nil }
            var moved: NSURL?
            try FileManager.default.trashItem(at: folderURL(for: itemID), resultingItemURL: &moved)
            return moved as URL?
        }
    }

    // MARK: - Spaces

    @discardableResult
    func createSpace(named name: String, now: Date = .now) throws -> Space {
        // New Spaces go last. Ones that were never ordered are numbered first, to have a last place.
        let spaces = try allSpaces()
        if spaces.contains(where: { $0.position == nil }) { try number(spaces, now: now) }
        let position = (SpaceTree.children(of: nil, in: try allSpaces()).compactMap(\.position).max() ?? -1) + 1
        return try write(Space(name: name, position: position, createdAt: now))
    }

    func space(id: UUID) throws -> Space {
        let url = spaceURL(for: id)
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw LibraryError.spaceNotFound(id)
        }
        let space = try read(SpaceSidecar.self, from: Data(contentsOf: url), migrator: spaceMigrator).value
        guard space.id == id else { throw LibraryError.idMismatch(folder: id, sidecar: space.id) }
        return space
    }

    /// Every Space in sidebar order, each followed by the ones inside it. See `SpaceTree`.
    /// Spaces that were never ordered come last, by name.
    func allSpaces() throws -> [Space] {
        try readSpaces().spaces
    }

    /// The same, and apart from them the files that can't be read.
    func readSpaces() throws -> (spaces: [Space], unreadable: [UnreadableFile]) {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: spacesURL.path) else { return ([], []) }
        var unreadable: [UnreadableFile] = []
        let spaces = try fileManager.contentsOfDirectory(at: spacesURL, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .compactMap { UUID(uuidString: $0.deletingPathExtension().lastPathComponent) }
            .compactMap { id -> Space? in
                do {
                    return try space(id: id)
                } catch {
                    Self.logger.error("Skipping space \(id): \(error)")
                    if let file = UnreadableFile(.space, at: spaceURL(for: id), after: error) { unreadable.append(file) }
                    return nil
                }
            }
        return (SpaceTree.arranged(spaces), unreadable)
    }

    /// Moves a Space to `index` among the ones inside `parent`, or at the top level. Usually writes
    /// that one Space's file; its siblings are numbered afresh only when there is no room left.
    func moveSpace(id: UUID, into parent: UUID? = nil, to index: Int, now: Date = .now) throws {
        let spaces = try allSpaces()
        guard let current = spaces.first(where: { $0.id == id }) else { throw LibraryError.spaceNotFound(id) }
        let next = SpaceTree.moving(id, into: parent, at: index, in: spaces)
        guard next != spaces else { return }
        let siblings = SpaceTree.children(of: parent, in: next)
        guard let place = siblings.firstIndex(where: { $0.id == id }) else { return }
        try settleParents(of: spaces, now: now)

        let others = siblings.filter { $0.id != id }
        if !others.contains(where: { $0.position == nil }), current.position != nil,
            let position = Space.position(
                between: place > 0 ? others[place - 1].position : nil,
                and: place < others.count ? others[place].position : nil
            ) {
            try editSpace(id, now: now) {
                $0.parentID = parent
                $0.position = position
            }
        } else {
            try editSpace(id, now: now) { $0.parentID = parent }
            try number(siblings, now: now)
        }
    }

    /// Two Macs can leave a file naming a parent that can't hold it, which shows it at the top level.
    /// Before a move or a delete, writes that down, so clearing another Space's parent doesn't make
    /// this one valid and nest it. A parent with no file may still be syncing, so that one is kept.
    private func settleParents(of shown: [Space], now: Date) throws {
        let ids = Set(shown.map(\.id))
        for space in shown where space.parentID == nil {
            guard let written = try self.space(id: space.id).parentID, ids.contains(written) else { continue }
            try editSpace(space.id, now: now) { $0.parentID = nil }
        }
    }

    /// Gives Spaces whole-number positions in the order given, writing only those that change.
    private func number(_ spaces: [Space], now: Date) throws {
        for (position, space) in spaces.enumerated() where space.position != Double(position) {
            try editSpace(space.id, now: now) { $0.position = Double(position) }
        }
    }

    /// Changes one Space, starting from what is on disk now.
    func editSpace(_ id: UUID, now: Date = .now, _ change: (inout Space) -> Void) throws {
        try locked {
            var space = try space(id: id)
            change(&space)
            try update(space, now: now)
        }
    }

    @discardableResult
    func update(_ space: Space, now: Date = .now) throws -> Space {
        let existing = try self.space(id: space.id)
        var updated = space
        updated.createdAt = existing.createdAt
        updated.modifiedAt = now
        return try write(updated)
    }

    /// Removes the Space's file, and those of the Spaces inside it.
    /// Items keep the old id in `spaceIDs` and readers ignore ids with no Space file. Rewriting
    /// every member's sidecar would touch many files at once, and could drop membership on a Mac
    /// where the Space file simply hasn't synced yet.
    func delete(spaceID: UUID, now: Date = .now) throws {
        let url = spaceURL(for: spaceID)
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw LibraryError.spaceNotFound(spaceID)
        }
        let spaces = try allSpaces()
        try settleParents(of: spaces, now: now)
        // The Space itself goes last, so a delete that stops halfway can be tried again.
        for child in SpaceTree.children(of: spaceID, in: spaces) {
            try FileManager.default.removeItem(at: spaceURL(for: child.id))
        }
        try FileManager.default.removeItem(at: url)
    }

    // MARK: - Files

    /// Writes the sidecar and returns the item exactly as it will read back.
    @discardableResult
    private func write(_ item: Item) throws -> Item {
        var item = item
        item.createdAt = item.createdAt.wholeSeconds
        item.modifiedAt = item.modifiedAt.wholeSeconds
        item.deletedAt = item.deletedAt?.wholeSeconds
        item.ai.processedAt = item.ai.processedAt?.wholeSeconds
        try FileManager.default.createDirectory(at: folderURL(for: item.id), withIntermediateDirectories: true)
        let data = try Self.encoder.encode(ItemSidecar(schemaVersion: itemMigrator.currentVersion, value: item))
        try data.write(to: sidecarURL(for: item.id), options: .atomic)
        return item
    }

    @discardableResult
    private func write(_ space: Space) throws -> Space {
        var space = space
        space.createdAt = space.createdAt.wholeSeconds
        space.modifiedAt = space.modifiedAt.wholeSeconds
        try FileManager.default.createDirectory(at: spacesURL, withIntermediateDirectories: true)
        let data = try Self.encoder.encode(SpaceSidecar(schemaVersion: spaceMigrator.currentVersion, value: space))
        try data.write(to: spaceURL(for: space.id), options: .atomic)
        return space
    }

    private func read<Value>(_ type: Sidecar<Value>.Type, from data: Data, migrator: SchemaMigrator) throws -> Sidecar<Value> {
        // Nearly every file is up to date, and checking that first would parse it twice.
        if let sidecar = try? Self.decoder.decode(type, from: data), sidecar.schemaVersion == migrator.currentVersion {
            return sidecar
        }
        return try Self.decoder.decode(type, from: migrator.migrate(data))
    }

    func subfolderIDs(of url: URL) throws -> [UUID] {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: url.path) else { return [] }
        return try fileManager.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)
            .compactMap { UUID(uuidString: $0.lastPathComponent) }
    }

    static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
