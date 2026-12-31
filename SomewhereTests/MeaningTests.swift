import Foundation
import os
import Testing
@testable import Somewhere

@MainActor
@Suite(.enabled(if: WordMeaning.isAvailable, "macOS has no English word embedding here"))
final class MeaningTests {
    let folder: TemporaryFolder
    let store: LibraryStore
    let index: LibraryIndex
    let suite = "SomewhereTests-\(UUID().uuidString)"
    let defaults: UserDefaults

    init() throws {
        folder = try TemporaryFolder()
        store = LibraryStore(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory))
        index = try LibraryIndex(store: store, databaseURL: folder.url.appending(path: "index.sqlite"))
        defaults = try #require(UserDefaults(suiteName: suite))
    }

    deinit { UserDefaults.standard.removePersistentDomain(forName: suite) }

    /// A few saves about different things.
    private func fill() async throws -> (bread: Item, chair: Item, reef: Item) {
        let bread = try await store.create(Item(type: .link, title: "How to make sourdough bread at home, step by step"))
        let chair = try await store.create(Item(type: .note, text: "Small oak chair with a woven seat"))
        let reef = try await store.create(Item(type: .note, text: "Coral reef survey. Live coral cover rose this year"))
        try index.sync()
        return (bread, chair, reef)
    }

    // MARK: - Words

    @Test func relatedWordsAreCloserThanOthers() throws {
        let kitten = try #require(WordMeaning.of("kitten"))
        let cat = try #require(WordMeaning.of("A cat asleep on the sofa")), tax = try #require(WordMeaning.of("Tax return checklist"))
        #expect(kitten.closeness(to: cat) > 0.25)
        #expect(kitten.closeness(to: tax) < 0.25)
        #expect(WordMeaning.of("Kitten!") == kitten, "Case and punctuation don't matter")
    }

    @Test(arguments: ["", "  ", "🌅", "2027", "the of and", "zxcvq", "\0", "\u{301}"])
    func wordsWithNoSubjectHaveNoMeaning(_ text: String) throws {
        #expect(WordMeaning.of(text) == nil)
    }

    @Test func numbersComeBackFromTheIndexAsTheyWere() throws {
        let embedding = try #require(Embedding([3, 4]))
        #expect(embedding.values == [0.6, 0.8])
        #expect(Embedding(data: embedding.data) == embedding)
        #expect(Embedding(data: Data()) == nil)
        #expect(Embedding([0, 0]) == nil)
        #expect(try embedding.closeness(to: #require(Embedding([1]))) == 0, "From another model")
    }

    /// Everyday words must not outnumber the subject.
    @Test func longTextsAreAboutWhatTheyKeepComingBackTo() throws {
        let bread = try #require(WordMeaning.of("""
            Knead the dough until it feels smooth, then leave it somewhere warm for an hour. The bread will double in size. Shape the
            dough, score the top and slide the bread onto a hot stone. After forty minutes the crust should sound hollow. Let the
            bread cool on a rack before cutting, or the crumb turns gummy.
            """))
        let coral = try #require(WordMeaning.of("""
            Warm water is the main threat to a reef. When the sea stays hot for weeks the coral loses its colour and slowly starves.
            Some coral recovers if the water cools in time. Divers now move young coral from nurseries to the reef by hand, hoping it
            can outlast the next hot summer. Fish return within a year.
            """))
        let baking = try #require(WordMeaning.of("baking"))
        #expect(baking.closeness(to: bread) > 0.5)
        #expect(baking.closeness(to: coral) < 0.25)
        #expect(bread.closeness(to: coral) < 0.5)
        // Said twice, but not what it is about.
        #expect(try baking.closeness(to: #require(WordMeaning.of("How to make sourdough bread at home, step by step"))) > 0.25)
    }

    // MARK: - Search

    /// What a search in the open place shows, once it is done.
    private func found(_ text: String, in model: LibraryModel) async -> [UUID]? {
        model.query.text = text
        await model.textSearch?.value
        return model.textMatches
    }

    @Test func searchFindsWhatASaveIsAbout() async throws {
        let (bread, chair, reef) = try await fill()
        let model = LibraryModel(store: store, index: index)
        await model.reload()
        #expect(try index.search("furniture").isEmpty)
        #expect(await found("furniture", in: model) == [chair.id])
        #expect(await found("baking", in: model) == [bread.id])
        #expect(await found("ocean conservation", in: model) == [reef.id])
        #expect(await found("quantum physics", in: model) == [])
    }

    @Test func searchFollowsEditsAndTheTrash() async throws {
        let (bread, chair, _) = try await fill()
        try store.edit(itemID: chair.id) { $0.text = "Swimming lessons" }
        try store.trash(itemID: bread.id)
        let model = LibraryModel(store: store, index: index)
        await model.reload()
        #expect(await found("furniture", in: model) == [])
        #expect(await found("baking", in: model) == [])
        model.section = .trash
        await model.textSearch?.value
        #expect(model.textMatches == [bread.id])
    }

    /// A much closer save elsewhere must not hide the one here.
    @Test func eachPlaceHasItsOwnBestMatch() async throws {
        let space = try store.createSpace(named: "Home")
        let near = try await store.create(Item(type: .note, text: "Couch, armchair and footstool"))
        let here = try await store.create(Item(type: .note, text: "Oak shelves for the hall", spaceIDs: [space.id]))
        let model = LibraryModel(store: store, index: index)
        await model.reload()
        #expect(await found("sofa", in: model) == [near.id])
        model.section = .space(space.id)
        await model.textSearch?.value
        #expect(model.visibleItems.map(\.id) == [here.id])
    }

    @Test func theWordsThemselvesComeFirstAndTheSwitchTurnsTheRestOff() async throws {
        let (_, chair, _) = try await fill()
        let shop = try await store.create(Item(type: .note, text: "Tuesday, return the van key to the furniture people before noon"))
        let model = LibraryModel(store: store, index: index, defaults: defaults)
        await model.reload()
        #expect(await found("furniture", in: model) == [shop.id, chair.id])

        defaults.set(false, forKey: WordMeaning.settingKey)
        model.updateTextMatches()
        await model.textSearch?.value
        #expect(model.textMatches == [shop.id])
    }

    // MARK: - Pictures

    private func run(_ looks: LibraryBackfill<PictureLook>) async throws {
        looks.update(with: try store.allItems())
        while let task = looks.task { await task.value }
        looks.stop()
    }

    private func picture(_ type: ItemType, title: String = "") async throws -> Item {
        let file = folder.url.appending(path: "picture.png")
        try Fixtures.writeImage(width: 40, height: 30, to: file)
        return try await store.create(Item(type: type, title: title), original: file)
    }

    @Test func picturesAreLookedAtOnceAndFoundByWhatTheyShow() async throws {
        let shot = try await picture(.image), labelled = try await picture(.gif)
        let link = try await picture(.link)
        try store.edit(itemID: labelled.id) { $0.ai.imageLabels = ["poster"] }
        try index.sync()
        let calls = OSAllocatedUnfairLock(initialState: 0)
        let look = PictureLook(labels: ["beach", "sea"], embedding: try #require(Embedding([1, 0])))
        var saves = 0
        for _ in 0..<2 {
            try await run(await LookBackfill.make(store: store, index: index, defaults: defaults, look: { _ in calls.withLock { $0 += 1 }; return look }, didSave: { saves += 1 }))
        }
        #expect(calls.withLock { $0 } == 2 && saves == 1)
        #expect(try store.item(id: shot.id).ai.imageLabels == ["beach", "sea"])
        #expect(try store.item(id: labelled.id).ai.imageLabels == ["poster"], "What is there already stays")
        #expect(try store.item(id: link.id).ai.imageLabels.isEmpty)

        try index.sync()
        #expect(try index.idsWithLook() == [shot.id, labelled.id], "Kept when the save is indexed again")
        #expect(try index.searchByMeaning("seaside", among: [shot.id, link.id]) == [shot.id])
        try FileManager.default.removeItem(at: store.folderURL(for: shot.id))
        try index.sync()
        #expect(try index.idsWithLook() == [labelled.id])
    }

    @Test func aPictureThatFailsIsLeftForNextTime() async throws {
        let shot = try await picture(.image)
        try index.sync()
        try await run(await LookBackfill.make(store: store, index: index, defaults: defaults) { _ in throw PictureLook.Failure.nothingSeen })
        #expect(try index.idsWithLook().isEmpty)
        try await run(await LookBackfill.make(store: store, index: index, defaults: defaults))
        #expect(try index.idsWithLook() == [shot.id])
    }

    @Test func picturesAreLookedAtWhileAnySwitchThatNeedsItIsOn() async throws {
        let shot = try await picture(.image)
        try index.sync()
        for key in [WordMeaning.settingKey, SimilarSaves.settingKey, SpaceSuggestions.settingKey] { defaults.set(false, forKey: key) }
        try await run(await LookBackfill.make(store: store, index: index, defaults: defaults))
        #expect(try index.idsWithLook().isEmpty)
        defaults.set(true, forKey: SimilarSaves.settingKey)
        try await run(await LookBackfill.make(store: store, index: index, defaults: defaults))
        #expect(try index.idsWithLook() == [shot.id])
    }

    // MARK: - Similar saves

    @Test func similarSavesReadOrLookAlike() async throws {
        let (bread, chair, reef) = try await fill()
        let bench = try await store.create(Item(type: .link, title: "An oak bench and a woven chair"))
        let one = try await picture(.image), same = try await picture(.gif), other = try await picture(.screenshot)
        try index.sync()
        try index.setLook(#require(Embedding([1, 0.1])), of: one.id)
        try index.setLook(#require(Embedding([1, 0.2])), of: same.id)
        try index.setLook(#require(Embedding([0, 1])), of: other.id)

        let model = LibraryModel(store: store, index: index)
        await model.reload()
        #expect(await model.similar(to: chair).map(\.id) == [bench.id])
        #expect(await model.similar(to: one).map(\.id) == [same.id], "And not the other, though all are the same colour")
        #expect(await model.similar(to: bread).isEmpty)
        #expect(await model.similar(to: reef).isEmpty)
    }

    @Test func sharingOnlyWhatMostPhotosShowIsNotEnough() throws {
        let one = Item(type: .image), other = Item(type: .image)
        #expect(SimilarSaves.rank(one, among: [other], likeness: [other.id: Likeness(subject: 1, look: 0.4)]).isEmpty)
        #expect(SimilarSaves.rank(one, among: [other], likeness: [other.id: Likeness(subject: 0, look: 0.8)]).count == 1)
    }
}
