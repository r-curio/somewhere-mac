import Foundation

/// Searching and filtering. The query narrows whichever place is open, and stays while moving between them.
extension LibraryModel {
    /// What the grid shows, in order.
    var visibleItems: [Item] {
        let snapshot = snapshot, matches = textMatches
        var query = self.query
        if let previewColour, !query.picks.contains(.colour(previewColour)) { query.toggle(.colour(previewColour)) }
        let section: LibrarySection = previewColour != nil && !self.query.isActive && self.section == .inbox ? .all : self.section
        // Sorting is off for a colour, so it doesn't decide between equal matches either.
        let order = !query.has(.colour) ? view.order : .newest
        if let visible = known.visible, visible.section == section, visible.query == query, visible.matches == matches, visible.order == order {
            return visible.items
        }
        var items = sortedItems(in: section, order)
        if query.isActive {
            var search = query
            if query.has(.space) { search.spaceIDs = SpaceTree.including(query.spaceIDs, in: snapshot.spaces) }
            items = search.matches(in: items, ranked: matches, pixelSizes: snapshot.pixelSizes)
        }
        known.visible = (section, query, matches, order, items)
        return items
    }

    /// Kept apart from the search, so typing doesn't put every save in order again.
    private func sortedItems(in section: LibrarySection, _ order: LibraryViewOptions.Order) -> [Item] {
        if let sorted = known.sorted, sorted.section == section, sorted.order == order { return sorted.items }
        let items = order.sorted(items(in: section))
        known.sorted = (section, order, items)
        return items
    }

    /// Return and the arrow keys navigate the ranked cards once search has finished.
    var hasTextResults: Bool { query.hasText && textMatches != nil }

    /// Typed words and colours put the best match first, whatever the order chosen for the library.
    var isRanked: Bool { query.hasText || query.has(.colour) }

    /// The result the keyboard is on.
    func currentResult(in items: [Item]) -> UUID? {
        items.contains { $0.id == cursor } ? cursor : items.first?.id
    }

    func moveCursor(by offset: Int) {
        let items = visibleItems
        guard let current = currentResult(in: items), let index = items.firstIndex(where: { $0.id == current }) else { return }
        cursor = items[min(max(index + offset, 0), items.count - 1)].id
        revealed = cursor
    }

    func clearSearch() {
        query = LibraryQuery()
    }

    func focusSearch() {
        closeItem()
        searchFocusRequests += 1
    }

    /// Shows everything in the library with a colour like this one.
    func searchColour(_ hex: String) {
        closeItem()
        if section == .inbox { sectionBeforeSearch = .inbox }
        section = .all
        query = LibraryQuery(colour: hex)
    }

    /// Called whenever the query changes.
    func queryChanged(from old: LibraryQuery) {
        if query.isActive, !old.isActive {
            // The window opens on the Inbox, but a search is for the whole library. The list of
            // tags has no saves of its own to search.
            if section == .inbox || section == .tags {
                sectionBeforeSearch = section
                section = .all
            }
        } else if !query.isActive, old.isActive {
            if let sectionBeforeSearch, section == .all { section = sectionBeforeSearch }
            sectionBeforeSearch = nil
        }
        if query.text != old.text {
            cursor = nil
            updateTextMatches(isTyping: old.hasText)
        }
        keepSelectionValid()
        // The results start at the top, not at the card that was in view before.
        heldCard = nil
    }

    /// Looks the words up again, after typing or when the library has changed.
    /// The previous results stay until the new ones are in. While `isTyping` it waits for a short pause, as
    /// putting results on screen takes longer than finding them. The first letter is answered at once.
    func updateTextMatches(isTyping: Bool = false) {
        textSearch?.cancel()
        guard query.hasText else {
            textMatches = nil
            return
        }
        let text = query.text
        let index = index
        let inTrash = section == .trash
        let items = searchedItems
        // Only in the place that is open: the best match elsewhere says nothing about those here.
        let place = defaults?.isOnByDefault(WordMeaning.settingKey) ?? true ? Set(self.items(in: section).map(\.id)) : []
        let meaning = meaning
        textSearch = Task(priority: .userInitiated) {
            if isTyping { try? await Task.sleep(for: Self.typingPause) }
            guard !Task.isCancelled else { return }
            let words = await Self.words(of: text, inTrash: inTrash, in: items, index: index)
            guard !Task.isCancelled else { return }
            // A word in only a few pages says which one it is. One in many says little, so those go last.
            let isTelling = words.pages.count <= Self.tellingPages
            let exact = isTelling ? words.saves + words.pages : words.saves
            // The words themselves never wait long for the rest. With none to show, what was there stays meanwhile.
            let hurry = Task {
                guard !exact.isEmpty, (try? await Task.sleep(for: .milliseconds(150))) != nil else { return }
                show(exact)
            }
            let related = await withTaskCancellationHandler {
                await Self.related(to: text, among: place.subtracting(exact), in: index, meaning: meaning)
            } onCancel: {
                hurry.cancel()
            }
            hurry.cancel()
            guard !Task.isCancelled else { return }
            let known = Set(related)
            show(exact + related + (isTelling ? [] : words.pages.filter { !known.contains($0) }))
        }
    }

    private static let tellingPages = 5
    private static let typingPause: Duration = .milliseconds(80)

    private func show(_ found: [UUID]) {
        if textMatches != found { textMatches = found }
        keepSelectionValid()
    }

    nonisolated private static func words(
        of text: String, inTrash: Bool, in items: [Item], index: LibraryIndex?
    ) async -> (saves: [UUID], pages: [UUID]) {
        (try? index?.searchWords(text, inTrash: inTrash)) ?? (saves: plainSearch(text, in: items), pages: [])
    }

    /// What is about the words without having them. Saves the model hasn't read yet, or all when there is none, are
    /// found with the word embedding in macOS.
    nonisolated private static func related(
        to text: String, among place: Set<UUID>, in index: LibraryIndex?, meaning: (any MeaningModel)?
    ) async -> [UUID] {
        guard let index, !place.isEmpty else { return [] }
        let close = await closest(to: text, among: place, in: index, meaning: meaning)
        guard !Task.isCancelled else { return [] }
        return close.found + ((try? index.searchByMeaning(text, among: place.subtracting(close.read))) ?? [])
    }

    nonisolated private static func closest(
        to text: String, among place: Set<UUID>, in index: LibraryIndex, meaning: (any MeaningModel)?
    ) async -> (found: [UUID], read: Set<UUID>) {
        guard let meaning, text.contains(where: \.isLetter), let search = try? await meaning.meaning(ofSearch: text) else { return ([], []) }
        guard !Task.isCancelled else { return ([], []) }
        return (try? index.search(for: search, among: place)) ?? ([], [])
    }

    /// Used when the index can't be opened: the same words, without the ranking.
    nonisolated private static func plainSearch(_ text: String, in items: [Item]) -> [UUID] {
        let words = SearchMatch.words(in: text)
        let found = items.filter { item -> Bool in
            var fields: [String?] = [item.title, item.text, item.note, item.summary, item.ai.ocrText, item.source.appName, item.source.url?.absoluteString]
            fields += item.tags
            fields += item.ai.imageLabels
            let haystack: String = fields.compactMap { $0 }.joined(separator: "\n")
            return words.allSatisfy { !SearchMatch.ranges(of: [$0], in: haystack).isEmpty }
        }
        return found.map(\.id)
    }

    /// Drops filters on a Space or tag that no longer exists, so nothing is hidden by a chip with no name.
    func keepFiltersValid() {
        guard query.has(.space) || query.has(.tag) else { return }
        let ids = Set(spaces.map(\.id))
        let names = query.has(.tag) ? Set(usedTags.map(Tags.key)) : []
        var valid = query
        for pick in query.picks {
            switch pick {
            case .space(let id) where !ids.contains(id): valid.toggle(pick)
            case .tag(let tag) where !names.contains(Tags.key(tag)): valid.toggle(pick)
            default: break
            }
        }
        if valid != query { query = valid }
    }

    /// Count matching saves with all other filters in effect. Starting a search from
    /// Unsorted will search All saves, so the first menu uses that same scope.
    func filterCounts(_ group: LibraryQuery.Filter) -> [LibraryQuery.Pick: Int] {
        var search = query
        search.clear(group)
        if search.has(.space) { search.spaceIDs = SpaceTree.including(search.spaceIDs, in: spaces) }
        let place: LibrarySection = section == .inbox && !query.isActive ? .all : section
        let pool = search.matches(in: items(in: place), ranked: textMatches, pixelSizes: snapshot.pixelSizes)
        var counts: [LibraryQuery.Pick: Int] = [:]
        if group == .date {
            for range in LibraryQuery.DateRange.allCases {
                let start = range.start(now: .now, calendar: .current)
                counts[.date(range)] = pool.count { $0.createdAt >= start }
            }
        } else if group == .space {
            var parents: [UUID: UUID] = [:]
            for space in spaces { parents[space.id] = space.parentID }
            for item in pool {
                for id in Set(item.spaceIDs + item.spaceIDs.compactMap({ parents[$0] })) {
                    counts[.space(id), default: 0] += 1
                }
            }
        } else {
            for item in pool {
                for pick in group.values(for: item, pixels: snapshot.pixelSizes[item.id]) {
                    counts[pick, default: 0] += 1
                }
            }
        }
        return counts
    }

    // MARK: - What can be filtered by

    /// The Trash when it is open, and otherwise everything outside it.
    private var searchedItems: [Item] { section == .trash ? snapshot.trashed : snapshot.items }

    /// The types in use, in their usual order.
    var usedTypes: [ItemType] {
        let used = Set(searchedItems.map(\.type))
        return ItemType.allCases.filter(used.contains)
    }

    var usedTags: [String] {
        section == .trash ? Tags.counts(in: snapshot.trashed).map(\.name) : tagCounts.map(\.name)
    }

    /// Apps and sites things were saved from, most used first.
    var usedApps: [String] {
        let items = searchedItems
        if let apps = known.apps { return apps }
        let apps = Self.mostUsed(items.compactMap(\.source.appName))
        known.apps = apps
        return apps
    }
    var usedSites: [String] {
        let items = searchedItems
        if let sites = known.sites { return sites }
        let sites = Self.mostUsed(items.compactMap(\.source.site))
        known.sites = sites
        return sites
    }

    private static func mostUsed(_ names: [String]) -> [String] {
        var counts: [String: Int] = [:]
        for name in names { counts[name, default: 0] += 1 }
        return counts.keys.sorted { first, second in
            let (firstCount, secondCount) = (counts[first, default: 0], counts[second, default: 0])
            return firstCount != secondCount
                ? firstCount > secondCount : first.localizedStandardCompare(second) == .orderedAscending
        }
    }
}
