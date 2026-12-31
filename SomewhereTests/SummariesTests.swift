import AppKit
import Foundation
import os
import Testing
@testable import Somewhere

private let long = String(repeating: "Knead the dough until it feels smooth. ", count: 10)

struct SummariesRulesTests {
    @Test func onlyWhatTakesAWhileToRead() {
        for type in [ItemType.post, .quote, .note] {
            #expect(Summaries.canHave(Item(type: type, text: long)))
            #expect(!Summaries.canHave(Item(type: type, text: "Buy milk")))
        }
        for type in [ItemType.image, .screenshot, .gif, .video, .colour] { #expect(!Summaries.canHave(Item(type: type, text: long))) }
        #expect(Summaries.canHave(Item(type: .pdf)))
        #expect(Summaries.canHave(Item(type: .link, source: ItemSource(url: URL(string: "https://example.com")))))
        #expect(!Summaries.canHave(Item(type: .link, source: ItemSource(url: URL(filePath: "/etc/hosts")))))
    }

    @Test func aLongOneEndsWithASentence() {
        #expect(Summaries.tidied(" Two\nlines ") == "Two lines")
        let cut = Summaries.tidied(long + long)
        #expect(cut.count <= Summaries.maxLength && cut.hasSuffix("smooth."))
        // The only full stop is inside a number.
        let number = "Revenue grew to $4.2 billion " + String(repeating: "and on ", count: 80)
        #expect(Summaries.tidied(number).count == Summaries.maxLength + 1)
    }

    /// Search shows it as the reason a save was found.
    @Test func showsWhereItMatched() {
        var item = Item(type: .link, title: "Bread")
        item.summary = "How to knead dough"
        #expect(SearchMatch.place(for: ["knead"], in: item, title: item.title) == .words("How to knead dough"))
    }
}

@MainActor
final class SummariesBackfillTests {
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

    private func connection(_ provider: AIProvider = .ollama, since start: Date = .now, answer: @escaping @Sendable (String) -> String?) -> AIConnection {
        defaults.set(provider.rawValue, forKey: "AIProvider")
        defaults.set("small", forKey: "AIModel")
        defaults.set(start.timeIntervalSinceReferenceDate, forKey: "AISince")
        let keys = AIKeys(service: suite)
        if provider.needsKey { try? keys.set("secret", for: provider) }
        return AIConnection(defaults: defaults, keys: keys, session: FakeAI.session { request, body in
            guard request.httpMethod == "POST" else { return (200, #"{"data":[]}"#) }
            guard let summary = answer((body["messages"] as? [[String: String]])?.last?["content"] ?? "") else { return nil }
            let words = (try? JSONEncoder().encode(["summary": summary])) ?? Data()
            return (200, FakeAI.reply(summary == "refuse" ? "" : String(decoding: words, as: UTF8.self), from: provider))
        })
    }

    private func run(_ connection: AIConnection, read: @escaping Summaries.PageReader = { _ in "" }) async throws {
        let summaries = Summaries.make(store: store, defaults: defaults, connection: connection, read: read)
        summaries.update(with: try store.allItems())
        while let task = summaries.task { await task.value }
    }

    private func link() async throws -> UUID {
        try await store.create(Item(type: .link, source: ItemSource(url: URL(string: "https://example.com/bread")))).id
    }

    @Test func writesOnceAndMakesSavesFindable() async throws {
        let asked = OSAllocatedUnfairLock(initialState: [String]())
        let note = try await store.create(Item(type: .note, text: long)), short = try await store.create(Item(type: .note, text: "Buy milk"))
        let connection = connection { text in
            asked.withLock { $0.append(text) }
            return "How to bake\na sourdough loaf."
        }
        for _ in 0..<2 { try await run(connection) }
        #expect(try store.item(id: note.id).summary == "How to bake a sourdough loaf.")
        #expect(try store.item(id: short.id) == short)
        let texts = asked.withLock { $0 }
        #expect(texts.count == 1 && texts[0].contains("Knead the dough") && texts[0].hasSuffix("in English."))

        let index = try LibraryIndex(store: store, databaseURL: folder.url.appending(path: "index.sqlite"))
        try index.sync()
        #expect(try index.search("sourdough") == [note.id])
    }

    /// macOS takes Tagalog for Indonesian, and a mix for anything.
    @Test(arguments: [
        ("La tarte est cuite sous la pâte puis retournée. ", "in French."),
        ("Bukas ng umaga pupunta kami sa palengke para bumili ng gulay. ", "in the language it is written in."),
        ("Grabe yung traffic kanina, I think work from home na lang bukas. ", "in the language it is written in."),
    ])
    func namesTheLanguageOnlyWhenItIsClear(text: String, ending: String) async throws {
        let note = Item(type: .note, text: String(repeating: text, count: 8))
        let connection = connection { $0.hasSuffix(ending) ? "Right" : "Wrong" }
        #expect(try await Summaries.write(for: note, in: store, connection: connection) == "Right")
    }

    @Test func oneTakenAwayDoesntComeBack() async throws {
        let note = try await store.create(Item(type: .note, text: long))
        try store.edit(itemID: note.id) { $0.summary = "" }
        try await run(connection { _ in
            Issue.record("Asked again")
            return "Back"
        })
        #expect(try store.item(id: note.id).summary == "")
    }

    @Test func anEditMadeMeanwhileWins() async throws {
        let note = try await store.create(Item(type: .note, text: long)), store = store
        try await run(connection { _ in
            _ = try? store.edit(itemID: note.id) { $0.summary = "Mine" }
            return "AI"
        })
        #expect(try store.item(id: note.id).summary == "Mine")
    }

    @Test func readsALinksPageAndOnlyItsStart() async throws {
        let link = try await link()
        try await run(connection { text in
            #expect(text.count < Summaries.maxWords + 200)
            return "Bread"
        }) { url in
            #expect(url.absoluteString == "https://example.com/bread")
            return String(repeating: long, count: 100)
        }
        #expect(try store.item(id: link).summary == "Bread")
    }

    @Test func aPageWithTooFewWordsIsntAskedAbout() async throws {
        let link = try await link()
        try await run(connection { _ in
            Issue.record("There was nothing to summarise")
            return "Made up"
        }) { _ in "Sign in" }
        #expect(try store.item(id: link).summary == "")
    }

    @Test func aPageThatCantBeReadNowIsReadNextTime() async throws {
        let link = try await link(), connection = connection { _ in "Bread" }
        try await run(connection) { _ in throw URLError(.notConnectedToInternet) }
        #expect(try store.item(id: link).summary == nil)
        try await run(connection) { _ in long }
        #expect(try store.item(id: link).summary == "Bread")
    }

    @Test func readsAPDF() async throws {
        let url = folder.url.appending(path: "a.pdf")
        var box = CGRect(x: 0, y: 0, width: 600, height: 400)
        let context = try #require(CGContext(url as CFURL, mediaBox: &box, nil))
        context.beginPDFPage(nil)
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        NSAttributedString(string: long, attributes: [.font: NSFont.systemFont(ofSize: 12)]).draw(in: box.insetBy(dx: 20, dy: 20))
        NSGraphicsContext.current = nil
        context.endPDFPage()
        context.closePDF()
        let pdf = try await store.create(Item(type: .pdf), original: url), scan = folder.url.appending(path: "b.pdf")
        try Fixtures.writePDF(pages: 1, to: scan)
        let pictures = try await store.create(Item(type: .pdf), original: scan)
        try await run(connection { $0.contains("Knead the dough") ? "Bread" : "Made up" })
        #expect(try store.item(id: pdf.id).summary == "Bread")
        #expect(try store.item(id: pictures.id).summary == "")
    }

    /// In a synced library the file can come after the rest.
    @Test func aPDFThatIsntThereYetIsReadNextTime() async throws {
        let url = folder.url.appending(path: "a.pdf")
        try Fixtures.writePDF(pages: 1, to: url)
        let pdf = try await store.create(Item(type: .pdf), original: url), file = try #require(store.originalURL(for: pdf))
        try FileManager.default.moveItem(at: file, to: url.appendingPathExtension("later"))
        try await run(connection { _ in "Bread" })
        #expect(try store.item(id: pdf.id).summary == nil)
        try FileManager.default.moveItem(at: url.appendingPathExtension("later"), to: file)
        try await run(connection { _ in "Bread" })
        #expect(try store.item(id: pdf.id).summary == "")
    }

    @Test func oneIsWrittenWhenAskedFor() async throws {
        let note = try await store.create(Item(type: .note, text: long)), model = LibraryModel(store: store)
        await model.reload()
        let asked = OSAllocatedUnfairLock(initialState: 0)
        let working = connection { _ in
            asked.withLock { $0 += 1 }
            return "Bread"
        }
        async let first = model.writeSummary(for: note, connection: working), second = model.writeSummary(for: note, connection: working)
        let both = await [first, second]
        #expect(both == [true, true])
        #expect(asked.withLock { $0 } == 1 && model.items.first?.summary == "Bread" && model.summarising.isEmpty)

        model.edit([note.id]) { $0.summary = "" }
        #expect(await !model.writeSummary(for: note, connection: connection { _ in nil }))
        #expect(model.items.first?.summary == "" && model.summarising.isEmpty)
    }

    @Test func anAnswerEndsThePause() async throws {
        let isDown = OSAllocatedUnfairLock(initialState: true), note = Item(type: .note, text: long)
        let connection = connection { _ in isDown.withLock { $0 } ? nil : "Bread" }
        await #expect(throws: AIFailure.unreachable) { try await Summaries.write(for: note, in: store, connection: connection) }
        #expect(!connection.canAsk)
        isDown.withLock { $0 = false }
        #expect(try await Summaries.write(for: note, in: store, connection: connection) == "Bread")
        #expect(connection.canAsk && connection.problem == nil)
    }

    @Test func oneTheModelRefusesIsntAskedAgain() async throws {
        let note = try await store.create(Item(type: .note, text: long))
        try await run(connection { _ in "refuse" })
        #expect(try store.item(id: note.id).summary == "")
    }

    @Test func aServiceThatIsDownIsAskedAgainLater() async throws {
        let note = try await store.create(Item(type: .note, text: long))
        try await run(connection { _ in nil })
        #expect(try store.item(id: note.id) == note)
        try await run(connection { _ in "Bread" })
        #expect(try store.item(id: note.id).summary == "Bread")
    }

    /// Connecting a service must not send it, or charge for, everything saved before.
    @Test(arguments: [AIProvider.ollama, .mistral])
    func olderSavesOnlyGetOneOnThisMac(provider: AIProvider) async throws {
        defer { try? AIKeys(service: suite).set(nil, for: .mistral) }
        let old = try await store.create(Item(type: .note, text: long, createdAt: .now.addingTimeInterval(-600)))
        let new = try await store.create(Item(type: .note, text: long))
        let connection = connection(provider, since: .now.addingTimeInterval(-60)) { _ in "Bread" }
        try await run(connection)
        #expect(try store.item(id: new.id).summary == "Bread")
        #expect(try store.item(id: old.id).summary == (provider == .ollama ? "Bread" : nil))
        // Asked for by hand, it gets one either way.
        #expect(try await Summaries.write(for: old, in: store, connection: connection) == "Bread")
    }

    @Test func turningItOffWhileAPageIsReadSendsNothing() async throws {
        let link = try await link(), suite = suite
        try await run(connection { _ in
            Issue.record("Sent after it was turned off")
            return "AI"
        }) { _ in
            UserDefaults(suiteName: suite)?.set(false, forKey: Summaries.settingKey)
            return long
        }
        #expect(try store.item(id: link).summary == nil)
    }
}
