import CoreGraphics
import Foundation
import GRDB
import os
import Testing
@testable import Somewhere

/// What keeps the library light: work that isn't repeated, and results that are kept. They check what is done
/// rather than how long it takes.
@MainActor
final class PerformanceTests {
    let folder: TemporaryFolder
    let store: LibraryStore
    let databaseURL: URL

    init() throws {
        folder = try TemporaryFolder()
        store = LibraryStore(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory))
        databaseURL = folder.url.appending(path: "Index/index.sqlite")
    }

    // MARK: - Items kept beside the index

    /// As each save from the browser does.
    private func newProcess() -> LibraryStore { .keepingItems(at: store.rootURL, databaseURL: databaseURL) }

    @Test func aNewProcessOpensOnlyWhatChanged() async throws {
        try LibraryFixtures.generate(count: 100, in: store)
        let before = try newProcess().readItems().kept
        // Locked, so opening one again would lose it.
        for item in before { chmod(store.sidecarURL(for: item.id).path, 0) }
        let new = try await store.create(Item(type: .note, text: "New"))
        let after = try newProcess().readItems()
        #expect(after.unreadable.isEmpty)
        #expect(after.kept.filter { $0.id != new.id } == before && after.kept.count == before.count + 1)
    }

    @Test func aNewProcessSeesEditsAndWhatHasGone() async throws {
        let edited = try await store.create(Item(type: .note, text: "Edited")), gone = try await store.create(Item(type: .note, text: "Gone"))
        let damaged = try await store.create(Item(type: .note, text: "Damaged"))
        #expect(try newProcess().allItems().count == 3)
        try store.edit(itemID: edited.id) { $0.title = "One" }
        #expect(try newProcess().allItems().first { $0.id == edited.id }?.title == "One")
        // Within the same second and of the same size.
        try store.edit(itemID: edited.id) { $0.title = "Two" }
        try FileManager.default.removeItem(at: store.folderURL(for: gone.id))
        try Data("no".utf8).write(to: store.sidecarURL(for: damaged.id))
        for _ in 0..<2 {
            let read = try newProcess().readItems()
            #expect(read.kept.map(\.title) == ["Two"])
            #expect(read.unreadable.map(\.url) == [store.sidecarURL(for: damaged.id)])
        }
    }

    @Test func aDamagedOrMissingCopyCostsNothingButTime() async throws {
        let item = try await store.create(Item(type: .note, text: "Here"))
        _ = try newProcess().allItems()
        let url = SideDatabase.url("items", besideIndexAt: databaseURL)
        for suffix in ["-wal", "-shm"] { try? FileManager.default.removeItem(atPath: url.path + suffix) }
        try Data(repeating: 7, count: 9_000).write(to: url)
        #expect(try newProcess().allItems() == [item])
        try FileManager.default.removeItem(at: url)
        #expect(try newProcess().allItems() == [item])
        #expect(try newProcess().allItems() == [item])
    }

    // MARK: - Looks outlive the index

    @Test func looksSurviveANewVersionOfTheIndex() async throws {
        let item = try await store.create(Item(type: .image, title: "Poster"))
        let look = try #require(Embedding([3, 4]))
        do {
            let index = try LibraryIndex(store: store, databaseURL: databaseURL)
            try index.sync()
            try index.setLook(look, of: item.id)
        }
        try await DatabaseQueue(path: databaseURL.path).writeWithoutTransaction { try $0.execute(sql: "PRAGMA user_version = 3") }
        let index = try LibraryIndex(store: store, databaseURL: databaseURL)
        #expect(try index.search("poster").isEmpty, "The index itself starts again")
        try index.sync()
        #expect(try index.search("poster") == [item.id])
        #expect(try index.embeddings().looks == [item.id: look])
    }

    @Test func looksAreTakenOverFromAnOlderIndex() async throws {
        let kept = try await store.create(Item(type: .image)), gone = UUID()
        let look = try #require(Embedding([3, 4]))
        try FileManager.default.createDirectory(at: databaseURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        do {
            let old = try DatabaseQueue(path: databaseURL.path)
            try await old.write { db in
                try db.execute(sql: "CREATE TABLE look (id TEXT PRIMARY KEY, embedding BLOB NOT NULL); PRAGMA user_version = 5001")
                for id in [kept.id, gone] { try db.execute(sql: "INSERT INTO look VALUES (?, ?)", arguments: [id.uuidString, look.data]) }
            }
            try old.close()
        }
        let index = try LibraryIndex(store: store, databaseURL: databaseURL)
        #expect(try index.idsWithLook() == [kept.id, gone])
    }

    @Test func aLibraryOutOfReachKeepsItsLooks() async throws {
        let item = try await store.create(Item(type: .image))
        let index = try LibraryIndex(store: store, databaseURL: databaseURL)
        try index.sync()
        try index.setLook(#require(Embedding([1, 0])), of: item.id)
        let away = folder.url.appending(path: "Away")
        try FileManager.default.moveItem(at: store.itemsURL, to: away)
        try index.sync()
        try FileManager.default.moveItem(at: away, to: store.itemsURL)
        try index.sync()
        #expect(try index.idsWithLook() == [item.id])
    }

    // MARK: - Edits

    @Test func anEditShowsWhatIsThenOnDiskSoNothingChangesTwice() async throws {
        let space = try store.createSpace(named: "Ideas")
        let old = Date(timeIntervalSinceNow: -5_000)
        let item = try await store.create(Item(type: .note, text: "Oak chair", createdAt: old))
        let index = try LibraryIndex(store: store, databaseURL: databaseURL)
        let model = LibraryModel(store: store, index: index)
        await model.reload()
        let edits: [@MainActor () -> Void] = [
            { model.toggleFavorites([item.id]) }, { model.add([item.id], toSpace: space.id) }, { model.renameSpace(space.id, to: "Plans") },
            { model.setColour(SpaceColour.allCases.first, ofSpace: space.id) }, { model.trash([item.id]) }, { model.putBack([item.id]) },
        ]
        for (number, edit) in edits.enumerated() {
            let before = model.revision
            edit()
            #expect(model.revision == before + 1)
            let shown = model.snapshot
            await model.finishEdits()
            #expect(model.snapshot == shown && model.revision == before + 1, "Edit \(number)")
        }
        #expect(try store.item(id: item.id).isFavorite)
    }

    @Test(.enabled(if: WordMeaning.isAvailable, "macOS has no English word embedding here"))
    func whatDependsOnTheWordsFollowsOnceTheIndexHas() async throws {
        let item = try await store.create(Item(type: .note, text: "Oak chair"))
        let index = try LibraryIndex(store: store, databaseURL: databaseURL)
        let model = LibraryModel(store: store, index: index)
        await model.reload()
        let star = index.revision()
        model.toggleFavorites([item.id])
        await model.finishEdits()
        #expect(index.revision() == star)
        #expect(try index.searchByMeaning("furniture", among: [item.id]) == [item.id])

        let before = model.revision
        model.edit([item.id]) { $0.text = "Sourdough bread" }
        await model.finishEdits()
        #expect(index.revision() != star && model.revision == before + 2)
        #expect(try index.searchByMeaning("furniture", among: [item.id]).isEmpty, "Not what was in memory")
        #expect(try index.searchByMeaning("baking", among: [item.id]) == [item.id])

        // By another process, such as the MCP server.
        try store.edit(itemID: item.id) { $0.text = "Oak chair" }
        try LibraryIndex(store: store, databaseURL: databaseURL).sync()
        #expect(try index.searchByMeaning("furniture", among: [item.id]) == [item.id])
    }

    @Test func aSearchFollowsAnEditThatChangesNothingElse() async throws {
        let item = try await store.create(Item(type: .note, text: "zxcvq"))
        let index = try LibraryIndex(store: store, databaseURL: databaseURL)
        let model = LibraryModel(store: store, index: index)
        await model.reload()
        model.query.text = "zxcvq"
        await model.textSearch?.value
        #expect(model.textMatches == [item.id])
        // Words macOS has no meaning for, so only the index notices.
        model.edit([item.id]) { $0.text = "qvcxz" }
        await model.finishEdits()
        await model.textSearch?.value
        #expect(model.textMatches == [])
    }

    @Test func typingEndsWithTheResultsOfTheLastLetter() async throws {
        let poster = try await store.create(Item(type: .note, text: "poster")), post = try await store.create(Item(type: .note, text: "post"))
        let model = LibraryModel(store: store, index: try LibraryIndex(store: store, databaseURL: databaseURL), defaults: nil)
        await model.reload()
        for end in 1...6 { model.query.text = String("poster".prefix(end)) }
        await model.textSearch?.value
        #expect(model.textMatches == [poster.id])
        model.query.text = "post"
        await model.textSearch?.value
        #expect(Set(model.textMatches ?? []) == [poster.id, post.id])
    }

    // MARK: - Suggestions

    @Test func aStarDoesNotWorkOutTheSuggestionsAgain() async throws {
        let space = Space(name: "One")
        let filed = (0..<3).map { _ in Item(type: .note, tags: ["logo"], spaceIDs: [space.id], inInbox: false) }
        let loose = Item(type: .note, tags: ["logo"])
        func source(_ items: [Item], _ spaces: [Space] = [space], _ revision: Int64 = 1) -> SpaceSuggestions.Source {
            .init(items: items, spaces: spaces, embeddings: .init(meanings: revision, looks: 1))
        }
        func changed(_ change: (inout Item) -> Void) -> SpaceSuggestions.Source {
            var item = loose
            change(&item)
            return source(filed + [item])
        }
        let before = source(filed + [loose])
        #expect(before.isSame(as: changed { $0.isFavorite = true; $0.modifiedAt = .distantFuture; $0.palette = ["#000000"] }))
        #expect(!before.isSame(as: changed { $0.tags = [] }))
        #expect(!before.isSame(as: changed { $0.inInbox = false }))
        #expect(!before.isSame(as: changed { $0.spaceIDs = [space.id] }))
        #expect(!before.isSame(as: changed { $0.ai.sortedInto = space.id }))
        #expect(!before.isSame(as: changed { $0.source = ItemSource(url: URL(string: "https://example.com")) }))
        #expect(!before.isSame(as: source(filed)))
        #expect(!before.isSame(as: source(filed + [loose], [Space(id: space.id, name: "Two")])))
        #expect(!before.isSame(as: source(filed + [loose], [space], 2)))
    }

    /// The same answers as comparing every pair one at a time and putting them all in order.
    @Test func suggestionsAreThoseOfTheSlowWay() throws {
        var random = Numbers(state: 42)
        let spaces = (0..<7).map { Space(name: "zxcvq\($0)") }
        let words = (0..<12).map { "tag\($0)" }
        var embeddings = SaveEmbeddings()
        let items = (0..<400).map { number -> Item in
            let place = Int.random(in: 0..<7, using: &random), isFiled = number % 3 != 0
            var item = Item(
                type: .image, tags: (0..<Int.random(in: 0...3, using: &random)).map { _ in words[(place + Int.random(in: 0...2, using: &random)) % 12] },
                spaceIDs: !isFiled ? [] : number % 10 == 1 ? [spaces[place].id, spaces[(place + 1) % 7].id] : [spaces[place].id], inInbox: !isFiled,
                source: ItemSource(url: URL(string: "https://site\((place + Int.random(in: 0...1, using: &random)) % 7).com/a"))
            )
            if number % 17 == 0 { item.ai.sortedInto = spaces[place].id }
            func near(_ length: Int) -> Embedding? {
                Embedding((0..<length).map { Float($0 == place ? 2 : 0) + Float.random(in: -1...1, using: &random) })
            }
            if number % 5 != 0 { embeddings.subjects[item.id] = near(8) }
            if number % 4 != 0 { embeddings.looks[item.id] = near(16) }
            return item
        }
        let found = SpaceSuggestions.find(among: items, in: spaces, embeddings: embeddings)
        let slow = slowly(items, spaces, embeddings)
        #expect(found.mapValues(\.space) == slow.mapValues(\.space) && found.count > 20)
        for (id, suggestion) in found { #expect(abs(suggestion.confidence - (slow[id]?.confidence ?? 0)) < 0.0001) }
    }

    private func slowly(_ items: [Item], _ spaces: [Space], _ embeddings: SaveEmbeddings) -> [UUID: SpaceSuggestion] {
        let filed = items.filter { !$0.spaceIDs.isEmpty && !$0.isSortedByAI }
        var found: [UUID: SpaceSuggestion] = [:]
        for item in items where item.isUnsorted {
            let alike = filed.map { other -> (item: Item, worth: Double) in
                var worth = TagsAndSite(item).worth(of: TagsAndSite(other))
                if let one = embeddings.subjects[item.id], let two = embeddings.subjects[other.id] { worth += SimilarSaves.worth(ofSubject: one.closeness(to: two)) }
                if let one = embeddings.looks[item.id], let two = embeddings.looks[other.id] { worth += SimilarSaves.worth(ofLook: one.closeness(to: two)) }
                return (other, worth)
            }.filter { $0.worth >= 1 }.sorted { $0.worth > $1.worth }.prefix(6)
            var votes: [UUID: Double] = [:]
            for (other, worth) in alike { for space in other.spaceIDs { votes[space, default: 0] += worth } }
            guard let best = votes.max(by: { $0.value < $1.value }) else { continue }
            let confidence = best.value / (8 + alike.reduce(0) { $0 + $1.worth })
            if confidence >= SpaceSuggestions.threshold, best.key != item.ai.sortedInto { found[item.id] = .init(space: best.key, confidence: confidence) }
        }
        return found
    }

    private struct Numbers: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return (state ^ (state >> 33)) &* 0xff51_afd7_ed55_8ccd
        }
    }

    // MARK: - Pictures

    nonisolated private static func pixel() -> CGImage? {
        CGContext(
            data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )?.makeImage()
    }

    private func waitUntil(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<500 where !condition() { try? await Task.sleep(for: .milliseconds(10)) }
        return condition()
    }

    /// A cache that holds up decoding until it is told to go on.
    private func heldCache() -> (cache: ThumbnailCache, decoded: OSAllocatedUnfairLock<[String]>, go: DispatchSemaphore) {
        let decoded = OSAllocatedUnfairLock(initialState: [String]()), go = DispatchSemaphore(value: 0)
        return (ThumbnailCache { url, _ in
            decoded.withLock { $0.append(url.lastPathComponent) }
            go.wait()
            return Self.pixel()
        }, decoded, go)
    }

    @Test func aPictureAskedForTwiceIsDecodedOnce() async throws {
        let (cache, decoded, go) = heldCache()
        let asks = (0..<5).map { _ in Task { await cache.image(at: URL(filePath: "/a"), maxPixelSize: 100) != nil } }
        #expect(await waitUntil { decoded.withLock { $0.count } == 1 })
        asks[0].cancel()
        #expect(await asks[0].value == false, "It doesn't wait")
        go.signal()
        for ask in asks.dropFirst() { #expect(await ask.value) }
        #expect(decoded.withLock { $0 } == ["a"])
        #expect(cache.cachedImage(at: URL(filePath: "/a"), maxPixelSize: 100) != nil)
    }

    @Test func aCardThatHasScrolledAwayIsNotDecoded() async throws {
        let (cache, decoded, go) = heldCache()
        let most = max(2, ProcessInfo.processInfo.activeProcessorCount / 2)
        let first = (0..<most).map { number in Task { await cache.image(at: URL(filePath: "/first\(number)"), maxPixelSize: 100) != nil } }
        #expect(await waitUntil { decoded.withLock { $0.count } == most })
        let away = Task { await cache.image(at: URL(filePath: "/away"), maxPixelSize: 100) != nil }
        try await Task.sleep(for: .milliseconds(50))
        away.cancel()
        #expect(await away.value == false)
        // Asked for again afterwards, it is.
        let back = Task { await cache.image(at: URL(filePath: "/back"), maxPixelSize: 100) != nil }
        for _ in 0...most { go.signal() }
        for task in first + [back] { #expect(await task.value) }
        #expect(!decoded.withLock { $0.contains("away") })
    }

    // MARK: - The pointer

    @Test func onlyTheCardUnderThePointerIsHovered() {
        let frames = CardFrames(), one = UUID(), two = UUID()
        frames.frames = [one: CGRect(x: 0, y: 0, width: 100, height: 100), two: CGRect(x: 0, y: 200, width: 100, height: 100)]
        frames.visible = CGRect(x: 0, y: 0, width: 100, height: 300)
        let hover = GridHover(frames: frames)
        func hovered() -> [Bool] { [one, two].map { hover.card($0).isHovered } }
        hover.pointerMoved(to: CGPoint(x: 10, y: 20))
        #expect(hovered() == [true, false])
        #expect(hover.pointer(on: one) == CGPoint(x: 10, y: 20))
        // Scrolled, with the pointer still.
        frames.visible.origin.y = 210
        hover.update()
        #expect(hovered() == [false, true])
        #expect(hover.pointer(on: two) == CGPoint(x: 10, y: 30))
        frames.visible.origin.y = 130
        hover.update()
        #expect(hovered() == [false, false], "Between them")
        hover.pointerMoved(to: CGPoint(x: 10, y: 100))
        #expect(hovered() == [false, true])
        hover.pointerMoved(to: nil)
        #expect(hovered() == [false, false])
    }

    @Test func cardsPassingUnderAStillPointerAreNotHovered() async throws {
        let frames = CardFrames(), one = UUID(), two = UUID()
        frames.frames = [one: CGRect(x: 0, y: 0, width: 100, height: 100), two: CGRect(x: 0, y: 100, width: 100, height: 100)]
        frames.visible = CGRect(x: 0, y: 0, width: 100, height: 300)
        let hover = GridHover(frames: frames)
        func hovered() -> [Bool] { [one, two].map { hover.card($0).isHovered } }
        hover.pointerMoved(to: CGPoint(x: 10, y: 20))
        frames.visible.origin.y = 30
        hover.scrolled()
        #expect(hovered() == [true, false], "Still on the same card")
        frames.visible.origin.y = 110
        hover.scrolled()
        #expect(hovered() == [false, false])
        hover.pointerMoved(to: CGPoint(x: 10, y: 21))
        #expect(hovered() == [false, false])
        #expect(await waitUntil { hovered() == [false, true] }, "Once it stops")
    }

    // MARK: - Building cards

    /// One column of cards, four to a window.
    private func column(_ count: Int) -> [CardBuild.Place] {
        (0..<count).map { CardBuild.Place(id: UUID(), frame: CGRect(x: 0, y: CGFloat($0) * 100, width: 100, height: 90)) }
    }

    private func window(at top: CGFloat) -> CGRect { CGRect(x: 0, y: top, width: 100, height: 400) }

    @Test func cardsOutOfViewAreBuiltOneAtATimeNearestFirst() {
        let build = CardBuild(), places = column(40)
        func built() -> [Int] { places.indices.filter { build.built.contains(places[$0].id) } }
        build.show(places, visible: window(at: 0), held: nil, target: nil, aim: 0, buildsAhead: false)
        #expect(built() == [0, 1, 2, 3])
        #expect(!build.step(), "Nothing more until the place has settled")
        build.show(places, visible: window(at: 0), held: nil, target: nil, aim: 0, buildsAhead: true)
        #expect(built() == [0, 1, 2, 3])
        for last in 4...7 {
            #expect(build.step())
            #expect(built() == Array(0...last))
        }
        #expect(!build.step())
        #expect(places.allSatisfy { build.slot($0.id).isBuilt == build.built.contains($0.id) })
    }

    @Test func cardsJustScrolledPastAreKept() {
        let build = CardBuild(), places = column(40)
        func built() -> [Int] { places.indices.filter { build.built.contains(places[$0].id) } }
        build.show(places, visible: window(at: 0), held: nil, target: nil, aim: 0, buildsAhead: true)
        build.scrolled(to: window(at: 800))
        while build.step() {}
        #expect(built() == Array(0...15))
        // A jump shows what is there at once, and lets go of the rest one by one.
        build.scrolled(to: window(at: 3_000))
        #expect(built() == Array(0...15) + Array(30...33))
        while build.step() {}
        #expect(built() == Array(26...37))
    }

    @Test func nothingIsLetGoBeforeThePlaceHasSettled() {
        let build = CardBuild(), places = column(40)
        func show(buildsAhead: Bool) {
            build.show(places, visible: window(at: 0), held: nil, target: places[30].frame, aim: 1, buildsAhead: buildsAhead)
        }
        show(buildsAhead: false)
        #expect(!build.step())
        #expect(build.built.contains(places[30].id), "The grid may still be on its way there")
        show(buildsAhead: true)
        while build.step() {}
        #expect(!build.built.contains(places[30].id))
    }

    @Test func aCardTheGridAsksForIsDrawnAlongWithIt() {
        let build = CardBuild(), places = column(8), last = build.slot(places[7].id)
        build.show(places, visible: window(at: 0), held: nil, target: nil, aim: 0, buildsAhead: false)
        #expect(last.asked == 0 && !last.isBuilt)
        // Moved to the top by another order.
        build.show(places.reversed().enumerated().map { CardBuild.Place(id: $1.id, frame: places[$0].frame) },
                   visible: window(at: 0), held: nil, target: nil, aim: 0, buildsAhead: false)
        #expect(last.asked == 1 && last.isBuilt)
    }

    @Test func cardsAroundTheOneScrolledToAreThereAtOnce() {
        let build = CardBuild(), places = column(40)
        func has(_ range: ClosedRange<Int>) -> Bool { range.allSatisfy { build.built.contains(places[$0].id) } }
        func show(held: Int? = nil, target: Int?, aim: Int) {
            build.show(places, visible: window(at: 0), held: held.map { places[$0].frame }, target: target.map { places[$0].frame }, aim: aim, buildsAhead: true)
        }
        show(target: 1, aim: 0)
        #expect(build.built.count == 4, "It is in view, so there is nowhere to go")
        show(target: 30, aim: 1)
        #expect(has(27...33))
        while build.step() {}
        show(target: 30, aim: 1)
        #expect(!has(30...30), "Scrolled away from, it goes like any other")
        show(held: 20, target: nil, aim: 1)
        while build.step() {}
        #expect(has(17...23), "Kept for as long as it is held")
    }

    @Test func aCardThatLeavesIsForgotten() {
        let build = CardBuild(), places = column(4)
        build.show(places, visible: window(at: 0), held: nil, target: nil, aim: 0, buildsAhead: true)
        let leaving = build.slot(places[0].id)
        build.show(Array(places.dropFirst()), visible: window(at: 0), held: nil, target: nil, aim: 0, buildsAhead: true)
        #expect(!build.built.contains(places[0].id))
        #expect(leaving.isBuilt, "It is still there to be seen while it goes")
    }

    // MARK: - Background work

    @Test func aPictureIsLookedAtAgainOnlyWhenItChanged() throws {
        let file = folder.url.appending(path: "a.txt")
        try Data("one".utf8).write(to: file)
        let recent = RecentResults<String>(limit: 2)
        var looks = 0
        func look() throws -> String { try recent.value(for: file) { looks += 1; return try String(contentsOf: $0, encoding: .utf8) } }
        #expect(try look() == "one" && look() == "one" && looks == 1)
        try Data("three".utf8).write(to: file)
        #expect(try look() == "three" && looks == 2)
        struct Failure: Error {}
        let other = folder.url.appending(path: "b.txt")
        try Data("b".utf8).write(to: other)
        #expect(throws: Failure.self) { try recent.value(for: other) { _ in throw Failure() } }
        #expect(try recent.value(for: other) { _ in "again" } == "again")
    }

    @Test func olderSavesWaitWhileSavingPower() async throws {
        let new = Item(type: .note, text: "New"), old = Item(type: .note, text: "Old", createdAt: .now - 7_200)
        let made = OSAllocatedUnfairLock(initialState: [UUID]())
        let isSaving = OSAllocatedUnfairLock(initialState: true)
        let work = LibraryBackfill<Int>(.init(
            name: "test", settingKeys: ["PerformanceTests"], isNeeded: { _ in true },
            make: { item, _ in made.withLock { $0.append(item.id) }; return 1 }, save: { _, _ in }
        ), isSavingPower: { isSaving.withLock { $0 } })
        work.update(with: [new, old])
        while let task = work.task { await task.value }
        #expect(made.withLock { $0 } == [new.id])
        isSaving.withLock { $0 = false }
        work.update(with: [new, old])
        while let task = work.task { await task.value }
        #expect(made.withLock { $0 } == [new.id, old.id])
        work.stop()
    }
}
