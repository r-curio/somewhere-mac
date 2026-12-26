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

        var options = LibraryViewOptions()
        options.cardSize = 300
        options.order = .name
        options.layout = .list
        options.save(to: defaults)
        #expect(LibraryViewOptions(defaults) == options)

        defaults.set(9_000, forKey: "LibraryCardSize")
        #expect(LibraryViewOptions(defaults).cardSize == LibraryMetrics.cardSizes.upperBound)
    }

    @Test func theSliderCoversEverySize() {
        #expect(LibraryViewOptions.cardSize(at: 0) == LibraryMetrics.cardSizes.lowerBound)
        #expect(LibraryViewOptions.cardSize(at: 1) == LibraryMetrics.cardSizes.upperBound)
        var options = LibraryViewOptions()
        options.cardSize = LibraryViewOptions.cardSize(at: 0.25)
        #expect(abs(options.sliderValue - 0.25) < 0.001)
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
    @Test func everythingFitsInARoomyWindow() {
        let fit = ToolbarFit(width: 960)
        #expect(fit.showsSlider && fit.searchWidth == LibraryMetrics.searchWidth)
    }

    /// Adds up every control, the gaps and the least room for the title.
    @Test func neverNeedsMoreThanThereIs() {
        // The smallest sheet, with the sidebar open and then folded, with its buttons in the toolbar.
        let beside = SomewhereContainer.sm - LibraryMetrics.contentPadding * 2
        let hidden = SomewhereContainer.sm + LibraryMetrics.sidebarWidth - LibraryMetrics.foldedSidebarWidth
            - LibraryMetrics.sheetActionsClearance - LibraryMetrics.contentPadding
        for width in stride(from: min(beside, hidden), through: 1400, by: 1) {
            let fit = ToolbarFit(width: width)
            var parts: [CGFloat] = [78, 116, LibraryMetrics.minTitleWidth, fit.searchWidth ?? 40]
            if fit.showsSlider { parts.append(SomewhereSliderSize.width + SomewhereSpacing.s2) }
            let used = parts.reduce(0, +) + LibraryMetrics.toolbarGap * CGFloat(parts.count - 1)
            #expect(used <= width, "\(width)")
        }
        #expect(ToolbarFit(width: beside).searchWidth == nil)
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

    @Test func aNewOrderOrLayoutGoesToTheSelectedSave() async throws {
        let model = try await makeModel(items: 20)
        model.view.order = .oldest
        #expect(model.revealedNext == nil)
        let items = model.visibleItems
        model.select(items[3].id)
        model.view.order = .newest
        #expect(model.revealedNext == items[3].id)
        model.revealedNext = nil
        model.view.cardSize = 300
        #expect(model.revealedNext == nil)

        // A box leaves the keyboard elsewhere.
        model.select(boxed: [items[1].id, items[2].id], keeping: [])
        model.view.layout = .list
        #expect(model.revealedNext == items[2].id && model.cursor == items[2].id, "The first of them, newest first")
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

    @Test func aDragOnTheSliderIsSavedWhenItEnds() throws {
        let name = "SomewhereTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        var saved: LibraryViewOptions { LibraryViewOptions(defaults) }
        let model = LibraryModel(defaults: defaults) { _, _ in .empty }
        model.holdPlace()
        model.setCardSize(300)
        #expect(saved.cardSize == LibraryMetrics.defaultCardSize)
        model.releasePlace()
        #expect(saved.cardSize == 300)
        // VoiceOver moves the slider without a drag.
        model.setCardSize(320)
        #expect(saved.cardSize == 320)
        model.view.order = .name
        #expect(saved.order == .name)
    }

    @Test func stepsChangeTheColumnsByOne() async throws {
        let model = try await makeModel(items: 20)
        func columns() -> Int { MasonryLayout.library(width: model.gridWidth, cardSize: model.view.cardSize).columnCount }
        #expect(columns() == 4)
        model.resizeCards(.bigger)
        #expect(columns() == 3)
        model.resizeCards(.smaller)
        model.resizeCards(.smaller)
        #expect(columns() == 5)
        for _ in 0..<20 { model.resizeCards(.smaller) }
        #expect(model.cardSize(.smaller) == nil)
        for _ in 0..<20 { model.resizeCards(.bigger) }
        #expect(model.cardSize(.bigger) == nil)
    }

    @Test func theListMovesUpAndDownOneRow() async throws {
        let model = try await makeModel(items: 20)
        model.section = .all
        model.view.layout = .list
        let items = model.visibleItems
        model.moveSelection(.down, extending: false)
        #expect(model.selection == [items[0].id], "Nothing was selected, so it starts at the first")
        model.moveSelection(.down, extending: false)
        #expect(model.selection == [items[1].id])
        model.moveSelection(.right, extending: false)
        #expect(model.selection == [items[1].id])
    }

    @Test func anEmptyLibraryHasNothingToControl() async throws {
        let model = try await makeModel()
        #expect(model.hasNoCards)
        let size = model.view.cardSize
        model.resizeCards(.bigger)
        #expect(model.view.cardSize == size)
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

    @Test func cardsInViewAreAlwaysBuilt() {
        for height in [CGFloat(364), 900, 1344] {
            for top in stride(from: CGFloat(-20), to: 20_000, by: 333) {
                let visible = CGRect(x: 0, y: top, width: 100, height: height)
                let built = CardFrames.built(around: visible)
                #expect(built.minY <= top - height && built.maxY >= visible.maxY + height, "\(height) at \(top)")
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

    @Test func theGridScrollsByAsMuchAsTheHeldCardMoves() async throws {
        let model = try await makeModel(items: 120)
        model.section = .all
        func frame(of id: UUID) throws -> CGRect {
            let items = model.visibleItems, layout = MasonryLayout.library(width: model.gridWidth, cardSize: model.view.cardSize)
            model.cardFrames.place(items, model.placement(of: items, in: layout))
            return try #require(model.cardFrames.frames[id])
        }
        _ = try frame(of: model.visibleItems[0].id)
        model.cardFrames.visible = CGRect(x: 0, y: 2000, width: 1184, height: 800)
        model.holdPlace()
        let held = try #require(model.heldCard)
        let before = try frame(of: held.id)
        model.setCardSize(300)
        let after = try frame(of: held.id)
        // The same share of the window above the card as before.
        let top = 2000 + model.heldScroll
        #expect(abs((before.minY - 2000) / (800 - before.height) - (after.minY - top) / (800 - after.height)) < 0.001)
    }
}
