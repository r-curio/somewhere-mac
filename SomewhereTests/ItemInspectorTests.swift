import Foundation
import Testing
@testable import Somewhere

struct SimilarSavesTests {
    private let space = UUID()

    @Test func sharedTagsAndTheSameSiteCountMostAndOrderTheResults() {
        let item = Item(type: .image, tags: ["Serif", "type"], source: ItemSource(url: URL(string: "https://fonts.google.com/a")))
        let twoTags = Item(type: .quote, tags: ["serif", "Type"])
        let oneTagSameSite = Item(type: .image, tags: ["sérif"], source: ItemSource(url: URL(string: "https://www.fonts.google.com/b")))
        let sameSite = Item(type: .link, source: ItemSource(url: URL(string: "https://fonts.google.com/c")))
        let nothing = Item(type: .image)
        let ranked = SimilarSaves.rank(item, among: [nothing, sameSite, oneTagSameSite, twoTags, item])
        #expect(ranked.map(\.id) == [twoTags.id, oneTagSameSite.id, sameSite.id], "Tags match whatever their case or accents")
    }

    @Test func closeColoursCountButOnlyTheMainOnes() {
        let item = Item(type: .image, palette: ["#1E2127", "#F5F0E6", "#566377"])
        let alike = Item(type: .image, palette: ["#1F2228", "#F4EFE5", "#FF0000"])
        let accentOnly = Item(type: .image, palette: ["#FF0000", "#00FF00", "#0000FF", "#1E2127"])
        let ranked = SimilarSaves.rank(item, among: [accentOnly, alike])
        #expect(ranked.map(\.id) == [alike.id], "A colour fourth in the palette is too small a part to count")
    }

    @Test func oneSpaceOrTheSameTypeAloneIsNotEnough() {
        let item = Item(type: .image, spaceIDs: [space])
        let sameSpace = Item(type: .image, spaceIDs: [space])
        #expect(SimilarSaves.rank(item, among: [sameSpace]).isEmpty)
        let trashed = Item(type: .image, tags: ["a"], deletedAt: .now)
        #expect(SimilarSaves.rank(Item(type: .image, tags: ["a"]), among: [trashed]).isEmpty, "Nothing from the Trash")
    }

    @Test func kindsSortSavesIntoImagesVideosAndText() {
        #expect(SimilarKind(Item(type: .screenshot), hasPicture: true) == .images)
        #expect(SimilarKind(Item(type: .gif), hasPicture: true) == .videos)
        #expect(SimilarKind(Item(type: .quote), hasPicture: false) == .text)
        #expect(SimilarKind(Item(type: .link), hasPicture: true) == .images)
        #expect(SimilarKind(Item(type: .link), hasPicture: false) == .text)
        var film = Item(type: .post)
        film.originalFilename = "original.mp4"
        #expect(SimilarKind(film, hasPicture: true) == .videos)
    }
}

struct InspectorInfoTests {
    @Test @MainActor func aPictureKeepsItsShapeInsideTheSpaceAtTheTop() {
        let tall = CardSizing.inspectorPreviewWidth(of: .picture(aspectRatio: 0.75))
        #expect(tall == 150)
        #expect(CardSizing.pictureHeight(aspectRatio: 0.75, width: tall) <= LibraryMetrics.inspectorPictureHeight)
        #expect(CardSizing.inspectorPreviewWidth(of: .picture(aspectRatio: 2)) == LibraryMetrics.inspectorContentWidth, "A wide one stops at the sides")
        #expect(CardSizing.inspectorPreviewWidth(of: .note("Words")) == LibraryMetrics.inspectorContentWidth)
    }

    @Test func copyTakesTheLinkTheFileOrTheWords() {
        let page = URL(string: "https://example.com/a")!
        let file = URL(filePath: "/tmp/original.png")
        #expect(ItemCopy(Item(type: .link, source: ItemSource(url: page)), original: file) == .text(page.absoluteString))
        #expect(ItemCopy(Item(type: .image, source: ItemSource(url: page)), original: file) == .file(file))
        var quote = Item(type: .quote, title: "The page")
        quote.text = "The words"
        #expect(ItemCopy(quote, original: nil) == .text("The words"))
        #expect(ItemCopy(Item(type: .image), original: nil) == nil)
    }

    @Test func onlyWebPagesCanBeOpened() {
        #expect(ItemDetailText.page(Item(type: .link, source: ItemSource(url: URL(string: "HTTPS://example.com")))) != nil)
        #expect(ItemDetailText.page(Item(type: .pdf, source: ItemSource(url: URL(string: "file:///etc/hosts")))) == nil)
        #expect(ItemDetailText.page(Item(type: .image)) == nil)
    }
}

@MainActor
struct ItemInspectorModelTests {
    private func makeModel(_ items: [Item]) async -> LibraryModel {
        let model = LibraryModel { _, _ in LibrarySnapshot(items: items, spaces: [], pictures: [:]) }
        await model.reload()
        return model
    }

    @Test func aPlainClickShowsTheSaveAndMoreThanOneClosesIt() async {
        let items = (0..<4).map { Item(type: .note, title: "\($0)", createdAt: .now - Double($0)) }
        let model = await makeModel(items)
        model.select(items[0].id)
        #expect(model.inspectedItem?.id == items[0].id)
        model.select(items[1].id)
        #expect(model.inspectedItem?.id == items[1].id, "Another click moves the inspector to that save")
        model.select(items[2].id, .toggle)
        #expect(model.selection.count == 2 && model.inspectedItem == nil, "Command-click selects more, and the inspector gives way")
        model.select(items[2].id, .toggle)
        #expect(model.inspectedItem?.id == items[1].id, "Back to one")
        model.select(items[3].id, .range)
        #expect(model.inspectedItem == nil)
        model.selectAll()
        #expect(model.inspectedItem == nil)
    }

    @Test func aSimilarSaveOutsideThePlaceIsShownWithNothingSelected() async {
        var elsewhere = Item(type: .note, title: "Elsewhere")
        elsewhere.inInbox = false
        let here = Item(type: .note, title: "Here")
        let model = await makeModel([here, elsewhere])
        model.select(here.id)
        model.inspect(elsewhere.id)
        #expect(model.selection.isEmpty && model.inspectedItem?.id == elsewhere.id)
        #expect(model.handle(.escape, modifiers: []))
        #expect(model.inspectedItem == nil, "Esc closes it")
        model.inspect(here.id)
        #expect(model.selection == [here.id], "One the grid shows is selected there too")
    }

    @Test func leavingThePlaceClosesTheInspector() async {
        let item = Item(type: .note, title: "One")
        let model = await makeModel([item])
        model.select(item.id)
        model.section = .all
        #expect(model.inspectedItem == nil)
    }
}
