import CoreGraphics
import Foundation
import ImageIO
import Observation
import os
import SwiftUI

/// A place in the sidebar.
enum LibrarySection: Hashable, Sendable {
    case inbox
    case all
    case favorites
    /// The list of tags. One opened from it is `tag`.
    case tags
    case trash
    case space(UUID)
    case tag(String)
}

/// The picture a card draws, with its shape, so the grid can lay out before it loads.
struct CardPicture: Equatable, Sendable {
    var url: URL
    /// Width over height.
    var aspectRatio: CGFloat
}

/// Everything the library window shows, read from disk in one go.
struct LibrarySnapshot: Equatable, Sendable {
    /// Everything that isn't in the Trash, newest first.
    var items: [Item]
    var spaces: [Space]
    var pictures: [UUID: CardPicture]
    /// What is in the Trash, last deleted first. Kept apart from `items`, so it stays out of every
    /// count, search and list that doesn't ask for it.
    var trashed: [Item] = []
    /// Each picture's size in pixels, from the index. Empty without one.
    var pixelSizes: [UUID: PixelSize] = [:]
    /// The site's icon, for links with no picture.
    var icons: [UUID: URL] = [:]
    /// Changes when what the saves are about does, so suggestions and similar saves follow an edit to a title
    /// once the index has. `nil` without an index.
    var meaningRevision: Int64?
    /// Saves and Spaces left out because their files can't be read.
    var unreadable: [UnreadableFile] = []

    static let empty = LibrarySnapshot(items: [], spaces: [], pictures: [:])

    /// Reads the library. Pictures already in `known` aren't measured again: thumbnails
    /// and originals are written once, so their size never changes.
    static func load(from store: LibraryStore, known: [UUID: CardPicture] = [:], index: LibraryIndex? = nil) throws -> LibrarySnapshot {
        let (items, trashed, unreadableItems) = try store.readItems()
        let (spaces, unreadableSpaces) = try store.readSpaces()
        var pictures: [UUID: CardPicture] = [:]
        var icons: [UUID: URL] = [:]
        let drawn = (items + trashed).filter { $0.type.isVisual || $0.type == .link || $0.type == .post }
        let measured = drawn.concurrentMap { known[$0.id] ?? store.cardPicture(for: $0) }
        for (item, picture) in zip(drawn, measured) {
            if let picture {
                pictures[item.id] = picture
            } else if item.type == .link, FileManager.default.fileExists(atPath: store.iconURL(for: item.id).path) {
                icons[item.id] = store.iconURL(for: item.id)
            }
        }
        // After reading the items, so the index is never behind what the grid shows.
        let pixelSizes = index?.syncedPixelSizes() ?? [:]
        return LibrarySnapshot(
            items: items, spaces: spaces, pictures: pictures, trashed: trashed, pixelSizes: pixelSizes, icons: icons,
            meaningRevision: index?.revision().meanings, unreadable: unreadableItems + unreadableSpaces
        )
    }
}

extension LibraryStore {
    /// The thumbnail, or the original image when there is no thumbnail, with its shape.
    func cardPicture(for item: Item) -> CardPicture? {
        let fileManager = FileManager.default
        var candidates = [thumbnailURL(for: item.id)]
        if item.type.isVisual, item.type != .video, let original = originalURL(for: item) {
            candidates.append(original)
        }
        for url in candidates where fileManager.fileExists(atPath: url.path) {
            if let ratio = ImageMetrics.aspectRatio(of: url) {
                return CardPicture(url: url, aspectRatio: ratio)
            }
        }
        return nil
    }
}

enum ImageMetrics {
    /// Width over height, read from the file's header without decoding the image.
    static func aspectRatio(of url: URL) -> CGFloat? {
        pixelSize(of: url).map { CGFloat($0.width) / CGFloat($0.height) }
    }

    /// The size the image is displayed at, read the same way.
    static func pixelSize(of url: URL) -> PixelSize? {
        if SVGImage.isSVG(url) { return SVGImage.pixelSize(of: url) }
        if PDFCover.isPDF(url) { return PDFCover.pixelSize(of: url) }
        guard
            let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? Int,
            let height = properties[kCGImagePropertyPixelHeight] as? Int,
            width > 0, height > 0
        else {
            return nil
        }
        // EXIF orientations 5 to 8 are turned a quarter, so width and height swap.
        let orientation = properties[kCGImagePropertyOrientation] as? Int ?? 1
        return orientation >= 5 ? PixelSize(width: height, height: width) : PixelSize(width: width, height: height)
    }
}

/// The library window's state. Reads happen off the main thread; a reload asked for
/// while one is running is folded into a single follow-up read.
@MainActor
@Observable
final class LibraryModel {
    /// `isFirst` asks for what can be shown at once, leaving out anything slow.
    typealias Loader = @Sendable (_ known: [UUID: CardPicture], _ isFirst: Bool) async throws -> LibrarySnapshot

    private(set) var snapshot = LibrarySnapshot.empty {
        didSet {
            known = Known()
            revision += 1
        }
    }
    /// Goes up whenever the saves change, and when the index has caught up with them.
    private(set) var revision = 0
    /// Answers that take reading every item, kept until the items change. Several views ask
    /// for them on every key typed.
    struct Known {
        var tagCounts: [Tags.Count]?
        var apps: [String]?
        var sites: [String]?
        var spaceCounts: [UUID: Int]?
        var visible: (section: LibrarySection, query: LibraryQuery, matches: [UUID]?, order: LibraryViewOptions.Order, items: [Item])?
        var sorted: (section: LibrarySection, order: LibraryViewOptions.Order, items: [Item])?
        var placed: (layout: MasonryLayout, items: [Item], placement: MasonryLayout.Placement)?
    }
    @ObservationIgnored var known = Known()
    private(set) var hasLoaded = false
    /// Whether the last read failed. What was read before that stays on screen.
    private(set) var couldNotLoad = false
    /// The unreadable files the user has seen and hidden, until the window closes.
    private var hiddenUnreadable: Set<UnreadableFile> = []
    /// Finds items by their words. `nil` if it could not be opened.
    @ObservationIgnored let index: LibraryIndex?
    /// Finds items by what they are about. `nil` where the search model can't run.
    @ObservationIgnored let meaning: (any MeaningModel)?
    /// Spaces whose nested ones are folded away. Remembered on this Mac, not in the library.
    var collapsedSpaces: Set<UUID> {
        didSet { defaults?.set(collapsedSpaces.map(\.uuidString).sorted(), forKey: Self.collapsedKey) }
    }
    static let collapsedKey = "CollapsedSpaces"
    var section: LibrarySection = .inbox { didSet { if section != oldValue { sectionChanged(from: oldValue) } } }
    /// The places opened, for the back and forward buttons.
    var history = PlaceHistory()
    var view: LibraryViewOptions {
        didSet {
            if view != oldValue {
                revealSelection()
                saveView()
            }
        }
    }
    @ObservationIgnored let defaults: UserDefaults?

    /// The words, colour and filters in the search field.
    var previewColour: String?
    var query = LibraryQuery() { didSet { if query != oldValue { queryChanged(from: oldValue) } } }
    /// What the index found for the query's words, best first. `nil` until there is an answer.
    var textMatches: [UUID]?
    @ObservationIgnored var textSearch: Task<Void, Never>?
    /// Searching from the Inbox or the list of tags moves to All saves; clearing the search goes back here.
    /// Until then All saves is a detour and not a place that was opened.
    @ObservationIgnored var sectionBeforeSearch: LibrarySection? {
        didSet { if oldValue != nil, sectionBeforeSearch == nil { history.open(section) } }
    }
    /// Goes up each time the search field should take the keyboard.
    var searchFocusRequests = 0
    /// The Space suggested for each unsorted item that has one. See `updateSuggestions`.
    var suggestions: [UUID: SpaceSuggestion] = [:]
    @ObservationIgnored var isSuggesting = false
    @ObservationIgnored var needsSuggestions = false
    /// What the suggestions were last worked out from.
    @ObservationIgnored var suggestedFrom: SpaceSuggestions.Source?
    /// The item the keyboard is on.
    var cursor: UUID?
    /// The item the keyboard last moved to, for scrolling to it. A click leaves the scroll position alone.
    var revealed: UUID? {
        // The keyboard has gone on to another card, so the grid no longer stays with the one before.
        didSet {
            guard let revealed else { return }
            reveals += 1
            if heldCard?.id != revealed { heldCard = nil }
        }
    }
    /// How often the grid was asked to scroll to an item. Unlike `revealed`, it doesn't change again once it has.
    private(set) var reveals = 0
    /// The item to scroll to once a new order or layout is on screen.
    @ObservationIgnored var revealedNext: UUID?
    var selection: Set<UUID> = [] {
        didSet {
            // One save on its own is shown beside the grid. More than one is a selection to act on.
            guard selection != oldValue else { return }
            let shown = selection.count == 1 ? selection.first : nil
            if shown != inspectedID { inspectedID = shown }
        }
    }
    /// The save shown in the inspector beside the grid: the one selected on its own, or a similar
    /// save picked from the inspector, which may be somewhere the grid doesn't show.
    var inspectedID: UUID? { didSet { inspectorChanged(from: oldValue) } }
    var inspectorTab = InspectorTab.info
    /// The kinds of save the inspector's similar saves show. Kept from one save to the next.
    var similarKinds = Set(SimilarKind.allCases)
    /// The saves a summary was asked for that isn't there yet.
    var summarising: Set<UUID> = []
    /// The tag the keyboard is on in the list of tags.
    var highlightedTag: String?
    /// Where a Shift-click's range starts.
    @ObservationIgnored var selectionAnchor: UUID?
    /// The width the grid has for its columns, so the arrow keys know what is beside what.
    @ObservationIgnored var gridWidth: CGFloat = 0
    /// Where the cards on screen are.
    @ObservationIgnored let cardFrames = CardFrames()
    /// The card under the pointer.
    @ObservationIgnored private(set) lazy var gridHover = GridHover(frames: cardFrames)
    /// What a card says after something was done to it from a menu.
    @ObservationIgnored let cardNotes = CardNotes()
    @ObservationIgnored var hasRoomForInspector = true
    @ObservationIgnored var isResizingWindow = false
    /// A visible card to anchor while the available grid width changes.
    var heldCard: CardFrames.Held?
    @ObservationIgnored var lettingGo: Task<Void, Never>?

    /// What an empty place shows arrives once per window, not again after each search or visit.
    @ObservationIgnored var seenEmptyScenes: Set<EmptyScene.Kind> = []

    /// The Settings page, which covers the library while it is open.
    @ObservationIgnored let settings = SettingsNavigation()

    /// The first steps, which cover a new library.
    @ObservationIgnored let welcome: Welcome

    /// The item open in the detail view, and the order its neighbours come in.
    var openItemID: UUID?
    @ObservationIgnored var openOrder: [UUID] = []
    /// Where in the window it was opened, so it can grow out of the card and shrink back.
    @ObservationIgnored var openedFrom = UnitPoint.center
    /// Items waiting for "Move to Trash?" to be answered.
    var pendingTrash: Set<UUID> = []
    /// Items in the Trash waiting for "Delete?" to be answered.
    var pendingDelete: Set<UUID> = []

    /// Where edits are written. `nil` in tests that only read.
    @ObservationIgnored let store: LibraryStore?
    /// Edits shown but not yet on disk. Reads are held back until it is zero, so a read
    /// that started before an edit can't briefly show the old state.
    @ObservationIgnored private var pendingEdits = 0
    /// Counts edits, so a read can tell whether one happened while it ran.
    @ObservationIgnored private var editCount = 0
    @ObservationIgnored private var lastEdit: Task<Void, Never>?

    /// How many times the library was actually read. Used by tests.
    @ObservationIgnored private(set) var loadCount = 0
    @ObservationIgnored private let loader: Loader
    @ObservationIgnored private var isLoading = false
    @ObservationIgnored private var needsAnotherLoad = false
    /// The saves are shown, but the index hasn't been brought up to date with them.
    @ObservationIgnored private var isIndexBehind = false
    /// There was an edit since the words in the search field were last looked up.
    @ObservationIgnored private var isSearchBehind = false

    private static let logger = Logger(subsystem: "com.rcurio.Nen", category: "Library")

    /// Without `defaults` nothing about the view is remembered, as in tests.
    init(
        store: LibraryStore? = nil, index: LibraryIndex? = nil, meaning: (any MeaningModel)? = nil, defaults: UserDefaults? = nil,
        loader: @escaping Loader
    ) {
        self.store = store
        self.index = index
        self.meaning = meaning
        self.defaults = defaults
        welcome = Welcome(defaults: defaults)
        view = defaults.map(LibraryViewOptions.init) ?? LibraryViewOptions()
        collapsedSpaces = Set((defaults?.stringArray(forKey: Self.collapsedKey) ?? []).compactMap(UUID.init))
        self.loader = loader
    }

    convenience init(
        store: LibraryStore, index: LibraryIndex? = nil, meaning: (any MeaningModel)? = nil, defaults: UserDefaults? = nil
    ) {
        self.init(store: store, index: index, meaning: meaning, defaults: defaults) { known, isFirst in
            // A dispatch queue rather than a task: syncing the index can wait on another
            // process, and tasks must not block the few threads they share.
            try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    continuation.resume(with: Result {
                        try LibrarySnapshot.load(from: store, known: known, index: isFirst ? nil : index)
                    })
                }
            }
        }
    }

    /// Reads the library again. Returns once the newest state is shown.
    func reload() async {
        guard !isLoading else {
            needsAnotherLoad = true
            return
        }
        isLoading = true
        defer { isLoading = false }
        repeat {
            needsAnotherLoad = false
            loadCount += 1
            let editsBefore = editCount
            do {
                // The index can take a while to build, so the saves are shown before it is.
                let isFirst = index != nil && !hasLoaded
                let next = try await loader(snapshot.pictures, isFirst)
                // An edit came in meanwhile, so this read may be missing it. Read again, or
                // leave that to the edit if it's still being written.
                guard editsBefore == editCount, pendingEdits == 0 else {
                    needsAnotherLoad = pendingEdits == 0
                    continue
                }
                let previous = snapshot
                if next != snapshot {
                    snapshot = next
                    keepSectionValid()
                }
                // Also with nothing else new, when the index has just caught up.
                if query.hasText, next != previous || isIndexBehind || isSearchBehind { updateTextMatches() }
                isSearchBehind = false
                if isIndexBehind { indexChanged() }
                isIndexBehind = isFirst
                if isFirst { needsAnotherLoad = true }
                // Only after a successful read, so an unreadable library never looks empty.
                hasLoaded = true
                couldNotLoad = false
                welcome.libraryRead(snapshot)
            } catch {
                Self.logger.error("Could not read the library: \(error)")
                couldNotLoad = true
            }
        } while needsAnotherLoad
    }

    /// The index knows more than it did, though the saves are the same.
    func indexChanged() { revision += 1 }

    /// The search model has read more saves, so a search that is open may find more.
    func searchChanged() {
        if query.hasText { updateTextMatches() }
    }

    func saveView() {
        if let defaults { view.save(to: defaults) }
    }

    // MARK: - Edits

    /// Shows a change straight away, then writes it off the main thread, one edit after
    /// another, and reads the library again so the window ends up matching the disk. `show` should leave
    /// exactly what `write` does, dates included, or that read changes everything a second time.
    func perform(show: (inout LibrarySnapshot) -> Void, write: @escaping @Sendable (LibraryStore) throws -> Void) {
        guard let store else { return }
        var shown = snapshot
        show(&shown)
        snapshot = shown
        keepSectionValid()

        pendingEdits += 1
        editCount += 1
        isSearchBehind = true
        let previous = lastEdit
        lastEdit = Task {
            await previous?.value
            do {
                try await Task.detached(priority: .userInitiated) { try write(store) }.value
            } catch {
                Self.logger.error("Could not save an edit: \(error)")
                CapturePanels.showMessage(String(localized: "Couldn’t save that"))
            }
            pendingEdits -= 1
            // A read that began before the write finished is out of date too.
            editCount += 1
            if pendingEdits == 0 { await reload() }
        }
    }

    /// Waits until every edit made so far is on disk.
    func finishEdits() async {
        await lastEdit?.value
    }

    // MARK: - What the window shows

    var items: [Item] { snapshot.items }
    var spaces: [Space] { snapshot.spaces }
    var trashed: [Item] { snapshot.trashed }

    /// Every file that can't be read, unless all of them have been hidden.
    var shownUnreadable: [UnreadableFile] {
        hiddenUnreadable.isSuperset(of: snapshot.unreadable) ? [] : snapshot.unreadable
    }

    /// There is a bar over the grid, about saves left out or a library that can't be read any more.
    var hasProblem: Bool { hasLoaded && couldNotLoad || !shownUnreadable.isEmpty }

    func hideUnreadable() { hiddenUnreadable.formUnion(snapshot.unreadable) }

    var inboxCount: Int { snapshot.items.reduce(0) { $0 + ($1.inInbox ? 1 : 0) } }

    var favoriteCount: Int { snapshot.items.reduce(0) { $0 + ($1.isFavorite ? 1 : 0) } }

    /// How many saves each Space shows. One that is in a Space and in another inside it counts once.
    var spaceCounts: [UUID: Int] {
        let items = snapshot.items
        if let counts = known.spaceCounts { return counts }
        let parents = Dictionary(snapshot.spaces.map { ($0.id, $0.parentID) }) { first, _ in first }
        let counts = items.reduce(into: [UUID: Int]()) { counts, item in
            let shownIn = Set(item.spaceIDs).union(item.spaceIDs.compactMap { parents[$0] ?? nil })
            for id in shownIn { counts[id, default: 0] += 1 }
        }
        known.spaceCounts = counts
        return counts
    }

    func items(in section: LibrarySection) -> [Item] {
        switch section {
        case .inbox: return snapshot.items.filter(\.inInbox)
        case .all: return snapshot.items
        case .favorites: return snapshot.items.filter(\.isFavorite)
        case .tags: return []
        case .trash: return snapshot.trashed
        case .space(let id):
            let shown = SpaceTree.including([id], in: snapshot.spaces)
            return snapshot.items.filter { !shown.isDisjoint(with: $0.spaceIDs) }
        case .tag(let name): return snapshot.items.filter { $0.tags.contains { Tags.matches($0, name) } }
        }
    }

    func title(for section: LibrarySection) -> String {
        switch section {
        case .inbox: String(localized: "Unsorted")
        case .all: String(localized: "All saves")
        case .favorites: String(localized: "Favorites")
        case .tags: String(localized: "Tags")
        case .trash: String(localized: "Trash")
        case .space(let id): snapshot.spaces.first { $0.id == id }?.name ?? ""
        case .tag(let name): name
        }
    }

    func picture(for item: Item) -> CardPicture? {
        snapshot.pictures[item.id]
    }

    func icon(for item: Item) -> URL? {
        snapshot.icons[item.id]
    }

    /// Falls back to All when the selected Space is deleted, and to the list of tags when the
    /// selected tag is no longer used.
    func keepSectionValid() {
        keepHistoryValid()
        switch section {
        case .inbox, .all, .favorites, .tags, .trash: break
        case .space(let id): if !snapshot.spaces.contains(where: { $0.id == id }) { section = .all }
        case .tag: if items(in: section).isEmpty { section = .tags }
        }
        keepFiltersValid()
        keepSelectionValid()
    }

    private func sectionChanged(from old: LibrarySection) {
        clearSelection()
        cursor = nil
        highlightedTag = nil
        // Another place starts at its top, not at the card that was in view in the last one.
        heldCard = nil
        if sectionBeforeSearch == nil { history.open(section) }
        // The list of tags has no saves to search or filter.
        if section == .tags, query.isActive {
            sectionBeforeSearch = nil
            clearSearch()
        }
        // What can be found and filtered by comes from the Trash or from outside it, never both.
        if (section == .trash) != (old == .trash) {
            known = Known()
            textMatches = nil
            keepFiltersValid()
        }
        if query.hasText { updateTextMatches() }
    }
}
