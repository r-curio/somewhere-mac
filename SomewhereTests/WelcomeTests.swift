import AppKit
import Testing
@testable import Somewhere

@MainActor
final class WelcomeTests {
    let folder: TemporaryFolder
    let store: LibraryStore
    let suite = "SomewhereTests-\(UUID().uuidString)"
    let defaults: UserDefaults

    init() throws {
        folder = try TemporaryFolder()
        store = LibraryStore(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory))
        defaults = try #require(UserDefaults(suiteName: suite))
    }

    deinit { UserDefaults.standard.removePersistentDomain(forName: suite) }

    private func opened() async -> LibraryModel {
        let model = LibraryModel(store: store, defaults: defaults)
        await model.reload()
        return model
    }

    private func save(_ text: String = "Note") async throws {
        try await store.create(Item(type: .note, text: text))
    }

    @Test func aNewLibraryStartsWithTheFirstStep() async {
        let model = LibraryModel(store: store, defaults: defaults)
        #expect(!model.welcome.isOpen, "nothing is known before the library is read")
        await model.reload()
        #expect(model.welcome.step == .save)
    }

    @Test func aLibraryInUseNeverShowsThem() async throws {
        try await save()
        #expect(await !opened().welcome.isOpen)
        // Nor once it has been emptied.
        try FileManager.default.removeItem(at: store.rootURL)
        #expect(await !opened().welcome.isOpen)
    }

    @Test func aSpaceOrADamagedFileCountsAsUse() async throws {
        let item = try await store.create(Item(type: .note, text: "Note"))
        try Data("no".utf8).write(to: store.sidecarURL(for: item.id))
        #expect(await !opened().welcome.isOpen)

        defaults.removeObject(forKey: Welcome.key)
        try FileManager.default.removeItem(at: store.rootURL)
        try store.createSpace(named: "Posters")
        #expect(await !opened().welcome.isOpen)
    }

    @Test func withoutSettingsItStaysShut() async {
        let model = LibraryModel(store: store)
        await model.reload()
        #expect(!model.welcome.isOpen)
    }

    @Test func eachSaveGoesOnUntilTheExamples() async throws {
        let model = await opened()
        await model.reload()
        #expect(model.welcome.step == .save, "reading again is not a save")
        try await save()
        await model.reload()
        #expect(model.welcome.step == .screenshot)
        try await save()
        await model.reload()
        #expect(model.welcome.step == .examples)
        try await save()
        await model.reload()
        #expect(model.welcome.step == .examples, "that one is a choice")
        model.welcome.next()
        #expect(!model.welcome.isOpen)
    }

    @Test func skippingEndsThemForGood() async {
        await opened().welcome.finish()
        #expect(await !opened().welcome.isOpen)
    }

    /// macOS reopens Somewhere when Screen Recording is turned on.
    @Test func reopeningCarriesOnAtTheScreenshot() async throws {
        let model = await opened()
        try await save()
        await model.reload()
        #expect(await opened().welcome.step == .screenshot)
    }

    @Test func theExamplesGetASpaceOfTheirOwn() async throws {
        let model = await opened()
        model.welcome.next()
        await model.addExamples()
        #expect(model.items.isEmpty, "only on the last step")

        model.welcome.next()
        await model.addExamples()
        let space = try #require(model.spaces.first)
        #expect(model.spaces.count == 1)
        #expect(model.section == .space(space.id))
        #expect(!model.welcome.isOpen && !model.welcome.isAddingExamples)
        #expect(model.items.count == SavePile.standard.cards.count)
        #expect(model.items.allSatisfy { $0.spaceIDs == [space.id] && !$0.inInbox })
        let pictures = model.items.filter { $0.type == .image }
        #expect(pictures.count == 4)
        #expect(pictures.allSatisfy { model.picture(for: $0) != nil && !$0.title.isEmpty && $0.source.url?.host() == "clevelandart.org" })
    }

    @Test func theKeysAreLeftToItsButtons() async {
        let model = await opened()
        #expect(!model.handle(.character("f"), modifiers: .command))
        #expect(model.searchFocusRequests == 0)
    }

    @Test(arguments: [CGSize(width: 1224, height: 704), CGSize(width: 660, height: 404), CGSize(width: 420, height: 404)])
    func thePileStepsFit(size: CGSize) {
        let rows = [SomewhereKeyCaps.Size.large.side, SomewhereControlSize.regular.height]
        let layout = EmptyPlaceLayout(size: size, scene: .pile, titles: Welcome.Step.screenshot.titles, rows: rows)
        #expect(layout.scale > 0.1)
        #expect(layout.art.height + layout.titleStyle.leading * 2 + rows.reduce(0, +) + layout.gap * 5 <= size.height + 0.01)
        #expect(layout.art.width <= size.width)
    }
}
