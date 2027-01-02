import CoreGraphics
import Foundation
import Testing
@testable import Somewhere

struct PlaceHistoryTests {
    private let space = LibrarySection.space(UUID())

    @Test func stepsBackAndForward() {
        var history = PlaceHistory()
        #expect(!history.canGoBack && !history.canGoForward)
        history.open(.all)
        history.open(space)
        #expect(history.goBack() == .all)
        #expect(history.goBack() == .inbox)
        #expect(history.goBack() == nil)
        #expect(history.goForward() == .all)
        #expect(history.canGoForward)
    }

    @Test func openingAPlaceDropsWhatWasAhead() {
        var history = PlaceHistory()
        history.open(.all)
        _ = history.goBack()
        history.open(.inbox)
        #expect(history.canGoForward, "The open place again changes nothing")
        history.open(space)
        #expect(history.places == [.inbox, space])
        #expect(!history.canGoForward)
    }

    @Test func dropsPlacesThatAreGone() {
        var history = PlaceHistory()
        history.open(.all)
        history.open(space)
        history.open(.all)
        history.open(.tag("kyoto"))
        history.keep { $0 != space }
        #expect(history.places == [.inbox, .all, .tag("kyoto")])
        #expect(history.index == 2)
        history.keep { $0 == .inbox }
        #expect(history.places == [.inbox] && history.index == 0)
    }

    @Test func forgetsTheOldestPlaces() {
        var history = PlaceHistory()
        for number in 0..<200 { history.open(.tag("\(number)")) }
        #expect(history.places.count == 50)
        #expect(history.places.last == .tag("199") && !history.canGoForward)
    }
}

struct LibraryViewOptionsTests {
    @Test func areRemembered() throws {
        let name = "SomewhereTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        #expect(LibraryViewOptions(defaults) == LibraryViewOptions())

        defaults.set(251, forKey: "LibraryCardSize")
        defaults.set("list", forKey: "LibraryLayout")
        #expect(LibraryViewOptions(defaults) == LibraryViewOptions())
        var options = LibraryViewOptions()
        options.order = .oldest
        options.save(to: defaults)
        #expect(LibraryViewOptions(defaults) == options)
    }

    @Test func sortsByNameAsFinderDoes() {
        let items = [
            Item(type: .note, text: "banana"), Item(type: .image, title: "Page 10"),
            Item(type: .image, title: "Page 2"), Item(type: .quote, text: "Apple"),
        ]
        #expect(LibraryViewOptions.Order.name.sorted(items).map(\.displayTitle) == ["Apple", "banana", "Page 2", "Page 10"])
        #expect(LibraryViewOptions.Order.oldest.sorted(items) == items.reversed())
        #expect(LibraryViewOptions.Order.newest.sorted(items) == items)
    }
}

@MainActor
struct ToolbarFitTests {
    @Test func searchAndInspectorFitTheirColumns() {
        #expect(ToolbarFit(width: 1095).searchWidth == 274)
        #expect(ToolbarFit(width: 781).searchWidth == 195)
        #expect(ToolbarFit(width: 500).searchWidth == 148)
        #expect(ToolbarFit(width: 350).searchWidth == nil)
        #expect(LibraryMetrics.inspectorWidth(in: 1300) == 314)
        #expect(LibraryMetrics.inspectorWidth(in: 1440) == 331)
        #expect(LibraryMetrics.inspectorWidth(in: 1920) == 352)
    }

    @Test func gridFitsTheLibraryAndReflowsBesideTheInspector() {
        let available = 1300 - LibraryMetrics.sidebarWidth - 2 * LibraryMetrics.contentPadding
        #expect(MasonryLayout.library(width: available, inspecting: false).columnCount == 5)
        #expect(MasonryLayout.library(width: available - 314, inspecting: true).columnCount == 3)
        #expect(MasonryLayout.library(width: 775, inspecting: true).columnCount == 4)
        #expect(MasonryLayout.library(width: 310, inspecting: true).columnCount == 2)
    }
}

@MainActor
final class LibraryToolbarModelTests {
    let folder: TemporaryFolder
    let store: LibraryStore

    init() throws {
        folder = try TemporaryFolder()
        store = LibraryStore(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory))
    }

    private func makeModel(items count: Int = 0) async throws -> LibraryModel {
        if count > 0 { try LibraryFixtures.generate(count: count, in: store) }
        let model = LibraryModel(store: store)
        await model.reload()
        model.gridWidth = 1144
        return model
    }

    @Test func backAndForwardStepThroughPlaces() async throws {
        let model = try await makeModel(items: 8)
        let space = LibrarySection.space(model.spaces[0].id)
        model.section = .all
        model.section = space
        model.goBack()
        #expect(model.section == .all)
        model.goBack()
        #expect(model.section == .inbox && !model.history.canGoBack)
        model.goForward()
        model.goForward()
        #expect(model.section == space && !model.history.canGoForward)
    }

    @Test func aDeletedSpaceLeavesTheHistory() async throws {
        let model = try await makeModel(items: 8)
        let space = model.spaces[0].id
        model.section = .space(space)
        model.section = .all
        try store.delete(spaceID: space)
        await model.reload()
        model.goBack()
        #expect(model.section == .inbox)
    }

    @Test func searchingFromTheInboxIsNotAPlaceOpened() async throws {
        let model = try await makeModel(items: 8)
        model.query.type = .note
        #expect(model.section == .all && !model.history.canGoBack)
        model.clearSearch()
        #expect(model.section == .inbox && !model.canGoBack)

        // Back still leads out of it, and keeps the search.
        model.query.type = .note
        #expect(model.canGoBack)
        model.goBack()
        #expect(model.section == .inbox && model.query.type == .note && !model.canGoBack)
        model.clearSearch()

        // A place chosen by hand during the search is one, as the sidebar does it.
        model.query.type = .note
        model.section = .all
        model.sectionBeforeSearch = nil
        model.goBack()
        #expect(model.section == .inbox)
    }

    @Test func favoritesTagsAndTrashAreInTheHistory() async throws {
        let model = try await makeModel(items: 8)
        let places: [LibrarySection] = [.favorites, .tags, .trash]
        for place in places { model.section = place }
        #expect(model.history.places == [.inbox] + places)
        await model.reload()
        model.goBack()
        #expect(model.section == .tags && model.hasNoCards)
        // A search leaves the list of tags for a moment, and back ends it there.
        model.query.type = .note
        #expect(model.section == .all && model.canGoBack)
        model.goBack()
        #expect(model.section == .tags && !model.query.isActive)
        model.goForward()
        #expect(model.section == .trash)
    }

    @Test func theTrashHasControlsWhenOnlyItHasSaves() async throws {
        let item = try await store.create(Item(type: .note, text: "Old"))
        let model = try await makeModel()
        #expect(!model.hasNoCards)
        model.trash([item.id])
        await model.finishEdits()
        #expect(model.hasNoCards)
        model.section = .trash
        #expect(!model.hasNoCards)
    }

    @Test func theOrderAppliesToEveryPlaceButNotToTheBestMatches() async throws {
        let model = try await makeModel(items: 20)
        model.section = .all
        let newest = model.visibleItems
        model.view.order = .oldest
        #expect(model.visibleItems == newest.reversed())
        #expect(!model.isRanked)

        for query in [LibraryQuery(colour: "#E5E7E1"), LibraryQuery(text: "fixture")] {
            model.query = query
            await model.textSearch?.value
            #expect(model.isRanked)
            let oldest = model.visibleItems
            #expect(oldest.count > 1)
            model.view.order = .name
            #expect(model.visibleItems == oldest)
            model.view.order = .oldest
        }
    }

    @Test func aNewOrderGoesToTheSelectedSave() async throws {
        let model = try await makeModel(items: 20)
        model.view.order = .oldest
        #expect(model.revealedNext == nil)
        let items = model.visibleItems
        model.select(items[3].id)
        model.view.order = .newest
        #expect(model.revealedNext == items[3].id)
        model.revealedNext = nil
        #expect(!model.handle(.character("+"), modifiers: .command))
        #expect(!model.handle(.character("-"), modifiers: .command))
        #expect(model.handle(.character("k"), modifiers: .command))
        #expect(model.searchFocusRequests > 0)
    }

    @Test func aSaveThatHasGoneIsNotSelectedAgainByABox() async throws {
        let model = try await makeModel(items: 20)
        model.section = .all
        let ids = model.visibleItems.map(\.id)
        model.trash([ids[0], ids[1]])
        model.select(boxed: [ids[1], ids[2]], keeping: [ids[0], ids[3]])
        #expect(model.selection == [ids[2], ids[3]])
        await model.finishEdits()
    }

    @Test func backOpensTheSpaceAroundANestedOne() async throws {
        let model = try await makeModel(items: 8)
        let nested = try #require(model.spaces.first { $0.parentID != nil }), parent = try #require(nested.parentID)
        model.section = .space(nested.id)
        model.section = .all
        model.setCollapsed(parent, true)
        model.goBack()
        #expect(model.section == .space(nested.id))
        #expect(model.listedSpaces.contains { $0.id == nested.id })
    }

    @Test func anEmptyLibraryHasNothingToControl() async throws {
        let model = try await makeModel()
        #expect(model.hasNoCards)
    }

    @Test func theMiddleCardIsHeldWhileTheSizeChanges() throws {
        let frames = CardFrames()
        let first = UUID(), middle = UUID()
        frames.frames = [first: CGRect(x: 20, y: 20, width: 100, height: 400), middle: CGRect(x: 20, y: 432, width: 100, height: 200)]
        frames.visible = CGRect(x: 0, y: 0, width: 200, height: 600)
        #expect(frames.cardToHold() == nil, "The top stays the top")

        frames.visible.origin.y = 200
        let held = try #require(frames.cardToHold())
        #expect(held.id == middle)
        #expect(abs(held.visible(around: frames.frames[middle]!, height: 600).minY - 200) < 0.001)
    }

    @Test func thereArePlacesForEveryCardThatIsKept() {
        for height in [CGFloat(364), 900, 1344] {
            for top in stride(from: CGFloat(-20), to: 20_000, by: 333) {
                let visible = CGRect(x: 0, y: top, width: 100, height: height)
                let seen = CardFrames.inSteps(visible), places = CardFrames.places(around: seen, windowHeight: height)
                #expect(seen.minY <= top && seen.maxY >= visible.maxY, "\(height) at \(top)")
                #expect(places.minY <= top - height * 2 && places.maxY >= visible.maxY + height * 2, "\(height) at \(top)")
            }
        }
    }

    @Test func framesFollowTheItemsWhenOnlyTheirOrderChanges() {
        let items = [Item(type: .image, title: "A"), Item(type: .image, title: "B")]
        let placement = MasonryLayout(availableWidth: 100, minColumnWidth: 100, spacing: 10).placement(forHeights: [50, 50])
        let frames = CardFrames()
        frames.place(items, placement)
        let first = frames.frames[items[0].id]
        frames.place(items.reversed(), placement)
        #expect(frames.frames[items[1].id] == first)
    }

}

extension LibraryToolbarModelTests {
    @Test func multiSelectCombinesGroupsAndRanksByNearestColour() {
        let a = UUID(), b = UUID()
        let first = Item(type: .image, tags: ["Café"], spaceIDs: [a], palette: ["#FFFFFF", "#FF0000"])
        let second = Item(type: .link, tags: ["DESIGN"], spaceIDs: [b], palette: ["#0000FF", "#FF0000"])
        let wrongType = Item(type: .pdf, tags: ["design"], spaceIDs: [a], palette: ["#FF0000"])
        let wrongSpace = Item(type: .image, tags: ["design"], palette: ["#FF0000"])
        let wrongTag = Item(type: .image, tags: ["other"], spaceIDs: [a], palette: ["#FF0000"])
        let wrongColour = Item(type: .image, tags: ["design"], spaceIDs: [a], palette: ["#00FF00"])
        let items = [first, second, wrongType, wrongSpace, wrongTag, wrongColour]
        var query = LibraryQuery()
        for pick in [LibraryQuery.Pick.type(.image), .type(.link), .space(a), .space(b),
                     .tag("cafe"), .tag("design"), .colour("#FF0000"), .colour("#0000FF")] {
            query.toggle(pick)
        }
        #expect(query.matches(in: items, ranked: nil, pixelSizes: [:]) == [second, first])
        query.toggle(.tag("design"))
        #expect(query.matches(in: items, ranked: nil, pixelSizes: [:]) == [first])
        query.clear(.tag)
        #expect(query.matches(in: items, ranked: nil, pixelSizes: [:]).count == 3)
        query.clearFilters()
        #expect(!query.isActive)
    }

    @Test func countsIgnoreOnlyTheirOwnGroupAndPreviewDoesNotCommit() async throws {
        let model = try await makeModel(items: 60)
        model.section = .all
        model.query.toggle(.type(.image))
        let counts = model.filterCounts(.type)
        #expect(counts[.type(.note)] == model.items.filter { $0.type == .note }.count)
        let images = model.visibleItems
        #expect(model.filterCounts(.status)[.status(.unstarred), default: 0] == images.filter { !$0.isFavorite }.count)
        model.previewColour = "#FF00FF"
        #expect(model.visibleItems.isEmpty)
        model.previewColour = nil
        #expect(model.visibleItems == images)
        #expect(model.query.picks == [.type(.image)])
        #expect(model.symbol(for: .status(.favorite)) == .starFill)
        #expect(model.symbol(for: .status(.unstarred)) == .starLine)
        #expect(model.symbol(for: .status(.filed)) == .folderLine)
        #expect(model.symbol(for: .status(.unsorted)) == .inboxLine)
    }

    @Test func filtersUseSpaceAppearanceAndCountNestedSavesOnce() async throws {
        let parent = try store.createSpace(named: "Design")
        let child = try store.createSpace(named: "Type")
        try store.editSpace(child.id) { $0.parentID = parent.id }
        try store.editSpace(parent.id) { $0.icon = "heart-fill"; $0.colour = "blue" }
        _ = try await store.create(Item(type: .note, text: "Both", spaceIDs: [parent.id, child.id], inInbox: false))
        _ = try await store.create(Item(type: .note, text: "Child", spaceIDs: [child.id], inInbox: false))
        let model = try await makeModel()
        let counts = model.filterCounts(.space)
        #expect(counts[.space(parent.id)] == 2)
        #expect(counts[.space(child.id)] == 2)
        model.query.toggle(.space(parent.id))
        #expect(model.visibleItems.count == 2)
        #expect(model.symbol(for: .space(parent.id)) == .hauntedHeart)
        #expect(model.tint(for: .space(parent.id)) == SomewhereTheme.daylight.space(.blue).color)
    }
}
