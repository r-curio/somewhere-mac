import Foundation
import Testing
@testable import Somewhere

@MainActor
@Suite(.enabled(if: WordMeaning.isAvailable, "macOS has no English word embedding here"))
final class AutomaticSortingTests {
    let folder: TemporaryFolder
    let store: LibraryStore
    let index: LibraryIndex
    let suite = "SomewhereTests-\(UUID().uuidString)"
    let defaults: UserDefaults
    let baking: Space
    let past = Date.now.addingTimeInterval(-60)

    init() async throws {
        folder = try TemporaryFolder()
        store = LibraryStore(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory))
        index = try LibraryIndex(store: store, databaseURL: folder.url.appending(path: "index.sqlite"))
        defaults = try #require(UserDefaults(suiteName: suite))
        baking = try store.createSpace(named: "Baking")
        for text in ["Banana bread with walnuts", "How to knead sourdough dough", "A rye loaf and bread rolls"] {
            _ = try await store.create(Item(type: .note, text: text, spaceIDs: [baking.id], inInbox: false, createdAt: past))
        }
    }

    deinit { UserDefaults.standard.removePersistentDomain(forName: suite) }

    private func turnOn(at date: Date = .now.addingTimeInterval(-30)) {
        defaults.set(date.timeIntervalSinceReferenceDate, forKey: AutomaticSorting.settingKey)
    }

    private func save(_ text: String, at date: Date = .now) async throws -> Item {
        try await store.create(Item(type: .note, text: text, createdAt: date))
    }

    private func open() -> LibraryModel { LibraryModel(store: store, index: index, defaults: defaults) }

    private func look(_ model: LibraryModel) async {
        await model.reload()
        await model.updateSuggestions()
        await model.finishEdits()
    }

    @Test func aSureNewSaveIsFiledAndTheRestStay() async throws {
        turnOn()
        let sure = try await save("Baking bread"), lessSure = try await save("Flour from the mill"), none = try await save("Quarterly tax")
        let model = open()
        await look(model)
        let filed = try store.item(id: sure.id)
        #expect(filed.spaceIDs == [baking.id] && !filed.inInbox && filed.isSortedByAI)
        #expect(Set(model.items(in: .inbox).map(\.id)) == [lessSure.id, none.id])
        #expect(model.suggestedSpace(for: lessSure.id)?.id == baking.id, "Still suggested")
        #expect(model.cardNotes.note(on: sure.id)?.text == "Added to Baking")
        #expect(try store.allSpaces().map(\.id) == [baking.id], "It never makes a Space")

        model.query.toggle(.status(.sortedByAI))
        #expect(model.visibleItems.map(\.id) == [sure.id])
    }

    @Test func itIsOffUntilTurnedOnAndLeavesOlderSavesAlone() async throws {
        let old = try await save("Baking bread", at: past)
        let model = open()
        await look(model)
        #expect(try store.item(id: old.id).isUnsorted)
        turnOn()
        await look(model)
        #expect(try store.item(id: old.id).isUnsorted)

        defaults.set(false, forKey: SpaceSuggestions.settingKey)
        let new = try await save("Baking bread")
        await look(model)
        #expect(try store.item(id: new.id).isUnsorted, "Not without suggestions")
    }

    /// More filed since can make AI sure of a save it wasn't sure of, but by then it isn't new.
    @Test func eachSaveGetsOneChance() async throws {
        turnOn()
        let table = try await save("Oak table and chair")
        let model = open()
        await look(model)
        let furniture = try store.createSpace(named: "Furniture")
        for text in ["Oak chair", "Oak table", "Oak bench and table"] {
            _ = try await store.create(Item(type: .note, text: text, spaceIDs: [furniture.id], inInbox: false, createdAt: past))
        }
        for model in [model, open()] {
            await look(model)
            #expect((model.suggestions[table.id]?.confidence ?? 0) >= AutomaticSorting.threshold)
            #expect(try store.item(id: table.id).isUnsorted, "Also in the next window")
        }
        // Saved within the same second, but only seen now.
        let late = try await save("Oak table and chair", at: table.createdAt)
        await look(model)
        #expect(try store.item(id: late.id).isSortedByAI)
    }

    @Test func undoingPutsItBackForGood() async throws {
        turnOn()
        let one = try await save("Baking bread"), two = try await save("Baking bread")
        let model = open()
        await look(model)
        #expect(model.areSortedByAI([one.id, two.id]))
        // From the menu, and by taking it out of the Space.
        model.putBackInUnsorted([one.id])
        model.remove([two.id], fromSpace: baking.id)
        await model.finishEdits()
        for model in [model, open()] {
            await look(model)
            for id in [one.id, two.id] {
                let item = try store.item(id: id)
                #expect(item.isUnsorted && item.spaceIDs.isEmpty && !item.isSortedByAI)
                #expect(model.suggestedSpace(for: id) == nil, "Nor is it suggested again")
            }
        }
        // By hand it can still go there, and is then the user's own.
        model.add([one.id], toSpace: baking.id)
        await model.finishEdits()
        let item = try store.item(id: one.id)
        #expect(item.spaceIDs == [baking.id] && !item.inInbox && !item.isSortedByAI)
    }

    @Test func puttingItInAnotherSpaceTooMakesItTheUsersOwn() async throws {
        turnOn()
        let bread = try await save("Baking bread")
        let model = open()
        await look(model)
        let ideas = try store.createSpace(named: "Ideas")
        model.add([bread.id], toSpace: ideas.id)
        model.remove([bread.id], fromSpace: baking.id)
        await model.finishEdits()
        let item = try store.item(id: bread.id)
        #expect(item.spaceIDs == [ideas.id] && !item.inInbox && !item.isSortedByAI)
    }

    @Test func whatTheUserIsLookingAtIsLeftToThem() async throws {
        turnOn()
        let bread = try await save("Baking bread")
        let model = open()
        await model.reload()
        model.select(bread.id)
        await model.updateSuggestions()
        #expect(model.inboxCount == 1 && model.suggestedSpace(for: bread.id)?.id == baking.id)
        model.clearSelection()
        await look(model)
        #expect(model.inboxCount == 1)
    }

    /// What AI filed must not make it surer of the next one.
    @Test func itDoesNotLearnFromItself() throws {
        let space = Space(name: "One")
        var filed = (0..<6).map { _ in Item(type: .note, tags: ["logo"], spaceIDs: [space.id], inInbox: false) }
        let logo = Item(type: .note, tags: ["logo"])
        #expect(!SpaceSuggestions.find(among: filed + [logo], in: [space], embeddings: SaveEmbeddings()).isEmpty)
        for index in filed.indices { filed[index].ai.sortedInto = space.id }
        #expect(SpaceSuggestions.find(among: filed + [logo], in: [space], embeddings: SaveEmbeddings()).isEmpty)
    }

    @Test func aPictureWaitsUntilItHasBeenLookedAtAndRead() {
        var shot = Item(type: .screenshot)
        shot.originalFilename = "original.png"
        #expect(!AutomaticSorting.isReady(shot, hasLook: false, readsText: false))
        #expect(!AutomaticSorting.isReady(shot, hasLook: true, readsText: true))
        #expect(AutomaticSorting.isReady(shot, hasLook: true, readsText: false))
        #expect(AutomaticSorting.isReady(shot, hasLook: false, readsText: true, now: .now.addingTimeInterval(25 * 60 * 60)), "But not for ever")
        shot.ai.ocrText = ""
        #expect(AutomaticSorting.isReady(shot, hasLook: true, readsText: true))
        #expect(AutomaticSorting.isReady(Item(type: .note), hasLook: false, readsText: true))
    }
}
