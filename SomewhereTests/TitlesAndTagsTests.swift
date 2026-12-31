import AppKit
import Foundation
import os
import Testing
@testable import Somewhere

struct ItemDescriptionTests {
    @Test func saysWhatIsKnown() {
        var item = Item(type: .screenshot, note: "For the cover", source: ItemSource(url: URL(string: "https://example.com/a%20b?utm=1")))
        item.ai.ocrText = "SUMMER SALE"
        item.ai.imageLabels = ["poster", "sand"]
        #expect(ItemDescription(item).text == """
            Type: screenshot
            Page: example.com/a b
            The picture shows: poster, sand
            Note: For the cover
            Words in the picture: SUMMER SALE
            """)
    }

    @Test func hasNothingToSayAboutAnEmptySave() {
        #expect(ItemDescription(Item(type: .image, text: " \n", source: ItemSource(appName: "Finder", url: URL(filePath: "/tmp/a.png")))).text == nil)
    }

    @Test func longTextIsCutShort() throws {
        let long = String(repeating: "字", count: 50_000)
        let post = Item(type: .post, title: "Ann", text: long, note: "Mine", ai: ItemAI(ocrText: long))
        let text = try #require(ItemDescription(post).text)
        #expect(text.count < ItemDescription.maxLength + 50 && text.contains("Title: Ann\nNote: Mine\nText: 字"))
    }

    @Test func readsAPDF() throws {
        let folder = try TemporaryFolder()
        let url = folder.url.appending(path: "a.pdf")
        try Fixtures.writePDF(pages: 2, to: url)
        #expect(ItemDescription.words(inPDFAt: url) == nil)
        try Data("no".utf8).write(to: url)
        #expect(ItemDescription.words(inPDFAt: url) == nil)

        var box = CGRect(x: 0, y: 0, width: 400, height: 200)
        let context = try #require(CGContext(url as CFURL, mediaBox: &box, nil))
        context.beginPDFPage(nil)
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        NSAttributedString(string: "Annual report", attributes: [.font: NSFont.systemFont(ofSize: 24)]).draw(at: NSPoint(x: 20, y: 80))
        NSGraphicsContext.current = nil
        context.endPDFPage()
        context.closePDF()
        #expect(ItemDescription.words(inPDFAt: url)?.contains("Annual report") == true)
    }
}

struct TitlesAndTagsRulesTests {
    @Test func waitsForALinksPageButNotForEver() {
        let link = Item(type: .link)
        #expect(!TitlesAndTags.isNeeded(link, now: link.createdAt))
        #expect(TitlesAndTags.isNeeded(link, now: link.createdAt + TitlesAndTags.linkWait + 1))
        #expect(TitlesAndTags.isNeeded(Item(type: .link, title: "Read")))
        #expect(!TitlesAndTags.isNeeded(Item(type: .colour, text: "#A4502B")))
    }

    @Test func onlyNamesWhatANameHelps() {
        for type in [ItemType.image, .screenshot, .gif, .video, .pdf] { #expect(TitlesAndTags.takesTitle(Item(type: type))) }
        for type in [ItemType.link, .post, .quote, .colour] { #expect(!TitlesAndTags.takesTitle(Item(type: type, text: String(repeating: "a", count: 500)))) }
        #expect(!TitlesAndTags.takesTitle(Item(type: .note, text: "Buy milk")))
        #expect(TitlesAndTags.takesTitle(Item(type: .note, text: String(repeating: "a", count: 500))))
        #expect(!TitlesAndTags.takesTitle(Item(type: .image, title: "Mine")))
    }

    @Test func leavesWhatTheUserWrote() {
        let found = TitlesAndTags.Found(draft: .init(title: "AI", tags: ["ai"]))
        var item = Item(type: .image, title: "Mine", tags: ["mine"])
        TitlesAndTags.fill(&item, with: found)
        #expect(item.title == "Mine" && item.tags == ["mine"] && item.ai.processedAt != nil)

        // Cleared by hand afterwards: nothing comes back.
        item.title = ""
        item.tags = []
        TitlesAndTags.fill(&item, with: found)
        #expect(item.title.isEmpty && item.tags.isEmpty && !TitlesAndTags.isNeeded(item))
    }

    @Test(arguments: [
        ("\"Summer Sale\"", "Summer Sale"), ("A beach at dusk.", "A beach at dusk"), ("Dr. No.", "Dr. No."), ("Two\nlines  here", "Two lines here"), ("  ", ""),
        ("\"Summer Sale\".", "Summer Sale"), ("“Summer Sale.”", "Summer Sale"), ("'90s poster", "'90s poster"), ("Stand for 27\"", "Stand for 27\""), ("\"", "\""), ("coral reef survey", "Coral reef survey"), ("iPhone case", "iPhone case"),
    ])
    func tidiesTitles(written: String, title: String) {
        #expect(TitlesAndTags.tidied(.init(title: written, tags: []), for: Item(type: .image), spelledAs: []).title == title)
    }

    @Test func tagsDontRepeatTheTypeOrTheSite() {
        let page = Item(type: .link, source: ItemSource(url: URL(string: "https://example.org/bread")))
        #expect(TitlesAndTags.tidied(.init(title: "", tags: ["Link", "bread", "example.org", "Example.org/bread", "image"]), for: page, spelledAs: []).tags == ["bread", "image"])
    }

    @Test func tagsFollowTheLibrarysSpelling() {
        let library = [Item(type: .note, tags: ["UI inspo", "Café"])]
        let draft = TitlesAndTags.Draft(title: "", tags: ["#ui inspo", "cafe", "Poster", "poster", " ", "One", "Two"])
        #expect(TitlesAndTags.tidied(draft, for: Item(type: .image), spelledAs: library).tags == ["UI inspo", "Café", "poster", "one"])
        #expect(TitlesAndTags.tidied(.init(title: String(repeating: "a", count: 300), tags: []), for: Item(type: .image), spelledAs: []).title.count == TitlesAndTags.maxTitleLength)
    }
}

@MainActor
final class TitlesAndTagsBackfillTests {
    let folder: TemporaryFolder
    let store: LibraryStore
    let picture: URL
    let suite = "SomewhereTests-\(UUID().uuidString)"
    let defaults: UserDefaults

    init() throws {
        folder = try TemporaryFolder()
        store = LibraryStore(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory))
        picture = folder.url.appending(path: "shot.png")
        try Fixtures.writeImage(width: 20, height: 10, to: picture)
        defaults = try #require(UserDefaults(suiteName: suite))
    }

    deinit { UserDefaults.standard.removePersistentDomain(forName: suite) }

    private struct Down: Error {}

    /// The user's own AI. It refuses or can't be reached when `answer` throws.
    private func connection(since start: Date = .distantPast, answer: @escaping @Sendable (String) throws -> TitlesAndTags.Draft) -> AIConnection {
        defaults.set(AIProvider.ollama.rawValue, forKey: "AIProvider")
        defaults.set("small", forKey: "AIModel")
        defaults.set(start.timeIntervalSinceReferenceDate, forKey: "AISince")
        return AIConnection(defaults: defaults, session: FakeAI.session { request, body in
            guard request.httpMethod == "POST" else { return (200, #"{"data":[]}"#) }
            do {
                let draft = try answer((body["messages"] as? [[String: String]])?.last?["content"] ?? "")
                let words = try JSONSerialization.data(withJSONObject: ["title": draft.title, "tags": draft.tags])
                return (200, FakeAI.reply(String(decoding: words, as: UTF8.self), from: .ollama))
            } catch AIFailure.refused {
                return (200, FakeAI.reply("", from: .ollama))
            } catch {
                return nil
            }
        })
    }

    private func make(
        label: @escaping TitlesAndTags.Labeler = { _ in [] }, answer: @escaping @Sendable (String) throws -> TitlesAndTags.Draft
    ) -> LibraryBackfill<TitlesAndTags.Found> {
        TitlesAndTags.make(store: store, defaults: defaults, connection: connection(answer: answer), label: label)
    }

    private func shot() async throws -> Item {
        try await store.create(Item(type: .screenshot, ai: ItemAI(ocrText: "Sale")), original: picture)
    }

    private func run(_ titles: LibraryBackfill<TitlesAndTags.Found>) async throws {
        titles.update(with: try store.allItems())
        while let task = titles.task { await task.value }
    }

    @Test func writesOnceAndMakesSavesFindable() async throws {
        let asked = OSAllocatedUnfairLock(initialState: [String]())
        let shot = try await shot()
        let colour = try await store.create(Item(type: .colour, text: "#A4502B"))
        for _ in 0..<2 {
            try await run(make(label: { _ in ["seashore"] }) { save in
                asked.withLock { $0.append(save) }
                return .init(title: "Beach poster.", tags: ["Holiday"])
            })
        }
        let done = try store.item(id: shot.id)
        #expect(done.title == "Beach poster" && done.tags == ["holiday"])
        #expect(try store.item(id: colour.id).ai.processedAt == nil)
        #expect(asked.withLock { $0 } == ["<save>\nType: screenshot\nThe picture shows: seashore\nWords in the picture: Sale\n</save>\nWrite its title and tags."])

        let index = try LibraryIndex(store: store, databaseURL: folder.url.appending(path: "index.sqlite"))
        try index.sync()
        for word in ["beach", "holiday"] { #expect(try index.search(word) == [shot.id]) }
    }

    @Test func anEditMadeMeanwhileWins() async throws {
        let shot = try await shot()
        let store = store
        try await run(make { _ in
            try store.edit(itemID: shot.id) { $0.title = "Mine"; $0.tags = ["mine"] }
            return .init(title: "AI", tags: ["ai"])
        })
        let done = try store.item(id: shot.id)
        #expect(done.title == "Mine" && done.tags == ["mine"])
    }

    @Test func aSaveTheModelRefusesIsTaggedFromItsPicture() async throws {
        let shot = try await shot()
        try await run(make(label: { _ in ["beach", "sand"] }) { _ in throw AIFailure.refused })
        let done = try store.item(id: shot.id)
        #expect(done.title.isEmpty && done.tags == ["beach", "sand"] && done.ai.processedAt != nil)
    }

    @Test func aModelThatIsBusyIsAskedAgainNextTime() async throws {
        let shot = try await shot()
        try await run(make(label: { _ in ["beach"] }) { _ in throw Down() })
        #expect(try store.item(id: shot.id) == shot)
        try await run(make { _ in .init(title: "Now", tags: []) })
        #expect(try store.item(id: shot.id).title == "Now")
    }

    @Test func aSaveWithATitleAndTagsNeedsNoModel() async throws {
        let mine = try await store.create(Item(type: .image, title: "Mine", tags: ["mine"], ai: ItemAI(ocrText: "")), original: picture)
        try await run(make(label: { _ in ["beach"] }) { _ in
            Issue.record("The answer would be thrown away")
            return .init(title: "", tags: [])
        })
        #expect(try store.item(id: mine.id).ai.processedAt != nil)
    }

    @Test func readsAPicturesWordsFirstUnlessThatIsOff() async throws {
        let written = try await store.create(Item(type: .image, tags: ["mine"]), original: picture)
        try await run(make { _ in .init(title: "", tags: []) })
        #expect(try store.item(id: written.id).ai.ocrText == "")

        defaults.set(false, forKey: TextBackfill.settingKey)
        let unread = try await store.create(Item(type: .image), original: picture)
        try await run(make { _ in .init(title: "", tags: []) })
        #expect(try store.item(id: unread.id).ai.ocrText == nil && store.item(id: unread.id).ai.processedAt != nil)
    }

    @Test func offWritesNothing() async throws {
        let shot = try await shot()
        defaults.set(false, forKey: TitlesAndTags.settingKey)
        try await run(make { _ in .init(title: "AI", tags: []) })
        #expect(try store.item(id: shot.id) == shot)
    }

    /// Connecting an AI must not send it everything saved before.
    @Test func onlyNewSavesAreSent() async throws {
        let old = try await store.create(Item(type: .note, text: "Old", createdAt: .now.addingTimeInterval(-60))), new = try await shot()
        let connection = connection(since: .now.addingTimeInterval(-30)) { text in
            #expect(!text.contains("Old"))
            return .init(title: "New", tags: ["new"])
        }
        try await run(TitlesAndTags.make(store: store, defaults: defaults, connection: connection, label: { _ in [] }))
        #expect(try store.item(id: old.id) == old)
        #expect(try store.item(id: new.id).tags == ["new"])
    }

    @Test func turningItOffWhileAPictureIsReadSendsNothing() async throws {
        let shot = try await shot(), suite = suite
        try await run(make(label: { _ in
            UserDefaults(suiteName: suite)?.set(false, forKey: TitlesAndTags.settingKey)
            return ["beach"]
        }) { _ in
            Issue.record("Sent after it was turned off")
            return .init(title: "AI", tags: ["ai"])
        })
        #expect(try store.item(id: shot.id) == shot)
    }

    @Test func aSaveMadeWhileItWasDownGetsAnotherTurn() async throws {
        let isDown = OSAllocatedUnfairLock(initialState: true), shot = try await shot()
        let connection = connection { _ in
            guard !isDown.withLock({ $0 }) else { throw Down() }
            return .init(title: "Back", tags: ["back"])
        }
        let titles = TitlesAndTags.make(store: store, defaults: defaults, connection: connection, label: { _ in [] })
        try await run(titles)
        #expect(try store.item(id: shot.id) == shot && !connection.canAsk)
        isDown.withLock { $0 = false }
        connection.refresh()
        await connection.finishChecking()
        try await run(titles)
        #expect(try store.item(id: shot.id).title == "Back")
    }
}
