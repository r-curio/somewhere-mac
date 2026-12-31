import Foundation
import Testing
@testable import Somewhere

@MainActor
@Suite(.enabled(if: WordMeaning.isAvailable, "macOS has no English word embedding here"))
final class SpaceSuggestionTests {
    let folder: TemporaryFolder
    let store: LibraryStore
    let index: LibraryIndex

    init() throws {
        folder = try TemporaryFolder()
        store = LibraryStore(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory))
        index = try LibraryIndex(store: store, databaseURL: folder.url.appending(path: "index.sqlite"))
    }

    private func note(_ text: String, in space: Space? = nil, tags: [String] = []) async throws -> Item {
        try await store.create(Item(type: .note, text: text, tags: tags, spaceIDs: space.map { [$0.id] } ?? [], inInbox: space == nil))
    }

    /// Two Spaces with a few saves in each. Their names say nothing.
    private func fill() async throws -> (first: Space, second: Space) {
        let first = try store.createSpace(named: "One"), second = try store.createSpace(named: "Two")
        for text in ["Banana bread with walnuts", "How to knead sourdough dough", "Baking a rye loaf"] { _ = try await note(text, in: first) }
        for text in ["Oak chair with a woven seat", "Walnut table and bench", "Reupholstered armchair"] { _ = try await note(text, in: second) }
        return (first, second)
    }

    private func loaded() async -> LibraryModel {
        let model = LibraryModel(store: store, index: index)
        await model.reload()
        await model.updateSuggestions()
        return model
    }

    // MARK: - Finding

    @Test func suggestsWhereSavesLikeItAre() async throws {
        let (baking, furniture) = try await fill()
        let loaf = try await note("Crusty bread rolls"), sofa = try await note("A small sofa and a footstool")
        let tax = try await note("Quarterly revenue and tax"), emoji = try await note("🌅")
        let model = await loaded()
        #expect(model.suggestions.mapValues(\.space) == [loaf.id: baking.id, sofa.id: furniture.id], "Nothing for \(tax.id) and \(emoji.id)")
    }

    @Test func aSpaceWithNothingInItIsSuggestedByItsName() async throws {
        let garden = try store.createSpace(named: "Gardening")
        let roses = try await note("Pruning roses and planting shrubs"), rent = try await note("Pay the rent on Friday")
        let model = await loaded()
        #expect(model.suggestions.mapValues(\.space) == [roses.id: garden.id], "Nothing for \(rent.id)")
    }

    @Test func aSaveTornBetweenTwoSpacesGetsNoSuggestion() async throws {
        let one = try store.createSpace(named: "One"), two = try store.createSpace(named: "Two")
        for space in [one, two] { for _ in 0..<3 { _ = try await note("Baking bread", in: space) } }
        _ = try await note("Baking bread")
        #expect(await loaded().suggestions.isEmpty)
    }

    @Test func savesInSeveralSpacesStillCount() throws {
        let spaces = [Space(name: "One"), Space(name: "Two"), Space(name: "Three")]
        let filed = (0..<6).map { _ in Item(type: .note, tags: ["logo"], spaceIDs: spaces.map(\.id), inInbox: false) }
        let logo = Item(type: .note, tags: ["logo"])
        #expect(SpaceSuggestions.find(among: filed + [logo], in: spaces, embeddings: SaveEmbeddings())[logo.id] != nil)
    }

    @Test func tagsSitesAndPicturesCountToo() throws {
        let one = Space(name: "One"), two = Space(name: "Two")
        let page = ItemSource(url: URL(string: "https://www.example.com/a"))
        let filed = (0..<3).map { _ in Item(type: .image, tags: ["Café"], spaceIDs: [one.id], inInbox: false, source: page) }
            + (0..<3).map { _ in Item(type: .image, spaceIDs: [two.id], inInbox: false) }
        let tagged = Item(type: .image, tags: ["cafe"], source: ItemSource(url: URL(string: "https://example.com/b")))
        let lookalike = Item(type: .image), other = Item(type: .image)
        var embeddings = SaveEmbeddings()
        for item in filed.suffix(3) + [lookalike] { embeddings.looks[item.id] = Embedding([1, 0]) }
        embeddings.looks[other.id] = Embedding([0, 1])
        let found = SpaceSuggestions.find(among: filed + [tagged, lookalike, other], in: [one, two], embeddings: embeddings)
        #expect(found.mapValues(\.space) == [tagged.id: one.id, lookalike.id: two.id])
    }

    @Test func onlyUnsortedSavesAndSpacesThatExistCount() throws {
        let space = Space(name: "One")
        let look = try #require(Embedding([1, 0]))
        let filed = (0..<3).map { _ in Item(type: .image, spaceIDs: [space.id], inInbox: false) }
        let kept = Item(type: .image, inInbox: false), already = Item(type: .image, spaceIDs: [space.id], inInbox: true)
        // Its Space was deleted, so it is waiting for another.
        let homeless = Item(type: .image, spaceIDs: [UUID()], inInbox: true)
        let items = filed + [kept, already, homeless]
        let embeddings = SaveEmbeddings(looks: Dictionary(uniqueKeysWithValues: items.map { ($0.id, look) }))
        #expect(SpaceSuggestions.find(among: items, in: [space], embeddings: embeddings).mapValues(\.space) == [homeless.id: space.id])
        #expect(SpaceSuggestions.find(among: items, in: [], embeddings: embeddings).isEmpty)
        #expect(SpaceSuggestions.find(among: [], in: [space], embeddings: embeddings).isEmpty)
    }

    // MARK: - Accepting

    @Test func aFilesEachSaveInItsOwnSuggestion() async throws {
        let (baking, furniture) = try await fill()
        let loaf = try await note("Crusty bread rolls"), sofa = try await note("A small sofa and a footstool"), tax = try await note("Quarterly tax")
        let model = await loaded()
        model.selection = [loaf.id, sofa.id, tax.id]
        #expect(model.handle(.character("a"), modifiers: []))
        await model.finishEdits()
        #expect(try store.item(id: loaf.id).spaceIDs == [baking.id])
        #expect(try store.item(id: sofa.id).spaceIDs == [furniture.id])
        #expect(model.items(in: .inbox).map(\.id) == [tax.id])
        #expect(model.selection == [tax.id], "Ready for another key")
        #expect(model.cardNotes.refusals == [tax.id: 1])
    }

    @Test func aWithNothingSuggestedShakesAndLeavesTheSave() async throws {
        let tax = try await note("Quarterly tax")
        let model = await loaded()
        model.select(tax.id)
        _ = model.handle(.character("a"), modifiers: [])
        #expect(model.cardNotes.refusals[tax.id] == 1)
        model.open(tax.id)
        _ = model.handle(.character("a"), modifiers: [])
        #expect(model.cardNotes.refusals[tax.id] == 2)
        #expect(model.openItemID == tax.id && model.inboxCount == 1)
    }

    @Test func clickingFilesOnlyThatSave() async throws {
        let (baking, furniture) = try await fill()
        let loaf = try await note("Crusty bread rolls"), sofa = try await note("A small sofa and a footstool"), tax = try await note("Quarterly tax")
        let model = await loaded()
        model.selection = [sofa.id, tax.id]
        model.acceptSuggestion(for: sofa.id)
        #expect(model.items(in: .space(furniture.id)).contains { $0.id == sofa.id })
        #expect(model.selection == [tax.id], "The rest stay selected")
        // Under the pointer, while another is selected.
        model.acceptSuggestion(for: loaf.id)
        #expect(model.items(in: .space(baking.id)).contains { $0.id == loaf.id })
        #expect(model.selection == [tax.id])
        await model.finishEdits()
    }

    @Test func theOpenSaveIsFiledAndTheNextOneOpens() async throws {
        let (baking, _) = try await fill()
        let loaf = try await note("Crusty bread rolls"), tax = try await note("Quarterly tax")
        let model = await loaded()
        model.open(loaf.id)
        model.acceptSuggestion(for: loaf.id)
        #expect(model.openItemID == tax.id)
        await model.finishEdits()
        #expect(try store.item(id: loaf.id).spaceIDs == [baking.id])
    }

    @Test func suggestionsFollowTheLibraryAndTheSwitch() async throws {
        let (baking, _) = try await fill()
        let loaf = try await note("Crusty bread rolls")
        let model = await loaded()
        #expect(model.suggestedSpace(for: loaf.id)?.id == baking.id)
        model.deleteSpace(baking.id)
        #expect(model.suggestedSpace(for: loaf.id) == nil, "At once")
        await model.finishEdits()
        await model.updateSuggestions()
        #expect(model.suggestions.isEmpty)

        let again = try store.createSpace(named: "Bread")
        await model.reload()
        await model.updateSuggestions()
        #expect(model.suggestedSpace(for: loaf.id)?.id == again.id)
    }

    @Test func theSwitchTurnsThemOffAndOn() async throws {
        let (baking, _) = try await fill()
        let loaf = try await note("Crusty bread rolls")
        let suite = "SomewhereTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let model = LibraryModel(store: store, index: index, defaults: defaults)
        await model.reload()
        for isOn in [true, false, true] {
            defaults.set(isOn, forKey: SpaceSuggestions.settingKey)
            await model.updateSuggestions()
            #expect(model.suggestions.mapValues(\.space) == (isOn ? [loaf.id: baking.id] : [:]))
        }
    }

    /// Edits come faster than a large library can be gone over.
    @Test func askingAgainWhileItIsAtWorkEndsWithTheNewest() async throws {
        let (baking, _) = try await fill()
        let loaf = try await note("Crusty bread rolls")
        let model = LibraryModel(store: store, index: index)
        await model.reload()
        let first = Task { await model.updateSuggestions() }
        while !model.isSuggesting { await Task.yield() }
        model.deleteSpace(baking.id)
        await model.updateSuggestions()
        await first.value
        #expect(model.suggestions[loaf.id] == nil)
        await model.finishEdits()
    }
}
