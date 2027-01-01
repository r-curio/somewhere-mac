import Foundation
import GRDB
import os
import Testing
@testable import Somewhere

/// Stands in for the search model. Each word it knows points its own way.
private final class StubModel: MeaningModel {
    static let subjects = ["ship", "bread", "chair"]
    let read = OSAllocatedUnfairLock<[String]>(initialState: [])
    let failsOn: String?

    init(failsOn: String? = nil) { self.failsOn = failsOn }

    private func meaning(_ text: String) throws -> Embedding {
        if let failsOn, text.contains(failsOn) { throw CocoaError(.fileReadUnknown) }
        let values = Self.subjects.map { Float(text.contains($0) ? 1 : 0) }
        return try #require(Embedding(values + [values.contains(1) ? 0 : 1]))
    }

    func meaning(ofSearch text: String) async throws -> Embedding { try meaning(text) }
    func meanings(ofWords parts: [String], title: String) async throws -> [Embedding] {
        read.withLock { $0 += parts }
        return try parts.map { try meaning(title + " " + $0) }
    }
    func meaning(ofPictureAt url: URL) async throws -> Embedding {
        read.withLock { $0.append("picture") }
        return try meaning("ship")
    }
}

@MainActor
final class DescribeItTests {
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

    private func read(with model: StubModel, progress: ReadingProgress = ReadingProgress()) async throws {
        try index.sync()
        let reading = SaveReading(store: store, index: index, model: model, defaults: defaults, progress: progress)
        reading.update(with: [])
        while let task = reading.task { await task.value }
        reading.stop()
    }

    private func picture(_ type: ItemType) async throws -> Item {
        let file = folder.url.appending(path: "picture.png")
        try Fixtures.writeImage(width: 40, height: 30, to: file)
        return try await store.create(Item(type: type), original: file)
    }

    private func found(_ text: String, in model: LibraryModel) async -> [UUID]? {
        model.query.text = text
        await model.textSearch?.value
        return model.textMatches
    }

    // MARK: - What is read

    @Test func longTextsAreCutIntoPartsWithoutLosingWords() {
        let lines = (0..<60).map { "Line \($0) has a few words in it, as most paragraphs do, and then some more." }
        let parts = SaveWords.parts(of: lines.joined(separator: "\n"))
        #expect(parts.count > 2 && parts.allSatisfy { $0.count <= SaveWords.partLength })
        #expect(parts.joined(separator: "\n") == lines.joined(separator: "\n"))

        let word = String(repeating: "word ", count: 1_000), kanji = String(repeating: "夜", count: 3_000)
        #expect(SaveWords.parts(of: word).joined(separator: " ").split(separator: " ").count == 1_000)
        #expect(SaveWords.parts(of: kanji).joined() == kanji, "No spaces to cut at")
        #expect(SaveWords.parts(of: " \n\n ").isEmpty)
        #expect(SaveWords(Item(type: .link), page: String(repeating: word, count: 50)).parts.count == SaveWords.maxParts)
    }

    @Test func aSaveWithNoWordsHasNoParts() {
        #expect(SaveWords(Item(type: .image)).parts.isEmpty)
        #expect(SaveWords(Item(type: .image, title: "Ferry")).parts == ["none"])
        #expect(SaveWords(Item(type: .note, text: "a")).stamp != SaveWords(Item(type: .note, text: "b")).stamp)
    }

    @Test func eachSaveIsReadOnceAndItsWordsAgainOnlyWhenTheyChange() async throws {
        let note = try await store.create(Item(type: .note, text: "A bread recipe")), shot = try await picture(.image)
        let model = StubModel(), progress = ReadingProgress()
        for _ in 0..<2 { try await read(with: model, progress: progress) }
        #expect(model.read.withLock { $0.sorted() } == ["A bread recipe", "picture"])
        #expect(try index.unreadSaves().saves.isEmpty && progress.left == nil)

        let space = try store.createSpace(named: "Home")
        try store.edit(itemID: note.id) { $0.spaceIDs = [space.id] }
        try await read(with: model)
        #expect(model.read.withLock { $0.count } == 2, "Filing it changes no words")

        try store.edit(itemID: note.id) { $0.text = "A chair" }
        try await read(with: model)
        #expect(model.read.withLock { $0.count } == 3)
        let all: Set = [note.id, shot.id]
        #expect(try await index.search(for: model.meaning(ofSearch: "chair"), among: all).found == [note.id])
        #expect(try await index.search(for: model.meaning(ofSearch: "bread"), among: all).found.isEmpty)

        try FileManager.default.removeItem(at: store.folderURL(for: note.id))
        try index.sync()
        #expect(try await index.search(for: model.meaning(ofSearch: "chair"), among: all).read == [shot.id])
    }

    @Test func oneThatFailsDoesNotHoldUpTheOthers() async throws {
        let bad = try await store.create(Item(type: .note, text: "A chair")), good = try await store.create(Item(type: .note, text: "A ship"))
        try await read(with: StubModel(failsOn: "chair"))
        #expect(try index.unreadSaves().saves.map(\.id) == [bad.id])
        try await read(with: StubModel())
        #expect(try index.unreadSaves().saves.isEmpty)
        _ = good
    }

    @Test func whatWasReadSurvivesANewVersionOfTheIndex() async throws {
        let note = try await store.create(Item(type: .note, text: "A ship"))
        try await read(with: StubModel())
        let url = folder.url.appending(path: "index.sqlite")
        try await DatabaseQueue(path: url.path).writeWithoutTransaction { try $0.execute(sql: "PRAGMA user_version = 3") }
        let next = try LibraryIndex(store: store, databaseURL: url)
        try next.sync()
        #expect(try next.unreadSaves().saves.isEmpty)
        #expect(try await next.search(for: StubModel().meaning(ofSearch: "ship"), among: [note.id]).found == [note.id])
    }

    @Test(arguments: [SearchModel.revision, SearchModel.revision + 1])
    func whatWasReadIsTakenOverFromAnOlderIndexOfTheSameModel(revision: Int) async throws {
        let note = try await store.create(Item(type: .note, text: "A ship")), ship = try await StubModel().meaning(ofSearch: "ship")
        let url = folder.url.appending(path: "older.sqlite")
        do {
            let old = try DatabaseQueue(path: url.path)
            try await old.write { db in
                try db.execute(sql: """
                    CREATE TABLE reading (id TEXT PRIMARY KEY, source TEXT, stamp TEXT, picture INTEGER NOT NULL DEFAULT 0);
                    CREATE TABLE part (id TEXT, number INTEGER, embedding BLOB NOT NULL, PRIMARY KEY (id, number)) WITHOUT ROWID;
                    PRAGMA user_version = \((600 + revision) * 1_000 + 1);
                    """)
                try db.execute(sql: "INSERT INTO reading VALUES (?, 'a', 'b', 0)", arguments: [note.id.uuidString])
                try db.execute(sql: "INSERT INTO part VALUES (?, 0, ?)", arguments: [note.id.uuidString, ship.data])
            }
            try old.close()
        }
        let next = try LibraryIndex(store: store, databaseURL: url)
        let isSame = revision == SearchModel.revision
        #expect(try next.wordsStamp(of: note.id) == (isSame ? "b" : nil))
        #expect(try next.search(for: ship, among: [note.id]).found == (isSame ? [note.id] : []))
    }

    @Test func olderSavesWaitWhileTheMacSavesPower() async throws {
        let old = try await store.create(Item(type: .note, text: "Old", createdAt: .now.addingTimeInterval(-7_200)))
        _ = try await store.create(Item(type: .note, text: "New"))
        try index.sync()
        let model = StubModel(), isSaving = OSAllocatedUnfairLock(initialState: true)
        let reading = SaveReading(
            store: store, index: index, model: model, defaults: defaults, progress: ReadingProgress(), isSavingPower: { isSaving.withLock { $0 } }
        )
        reading.update(with: [])
        while let task = reading.task { await task.value }
        #expect(model.read.withLock { $0 } == ["New"])
        #expect(try index.unreadSaves().saves.map(\.id) == [old.id])
        isSaving.withLock { $0 = false }
        reading.update(with: [])
        while let task = reading.task { await task.value }
        #expect(model.read.withLock { $0 } == ["New", "Old"])
        reading.stop()
    }

    @Test func nothingIsReadWithTheSwitchOff() async throws {
        _ = try await store.create(Item(type: .note, text: "A ship"))
        defaults.set(false, forKey: WordMeaning.settingKey)
        let model = StubModel()
        try await read(with: model)
        #expect(model.read.withLock { $0.isEmpty })
    }

    // MARK: - Search

    @Test func findsAnArticleByOneOfItsParagraphsAndAPictureByWhatItShows() async throws {
        let article = try await store.create(Item(type: .link, title: "Sunday", source: ItemSource(url: URL(string: "https://example.com/a"))))
        let shot = try await picture(.image)
        let filler = String(repeating: "Nothing in particular is said here. ", count: 60)
        try store.keepPageWords(filler + "\n" + filler + "\nHow to bake bread\n" + filler, of: article.id)
        let stub = StubModel()
        try await read(with: stub)
        let model = LibraryModel(store: store, index: index, meaning: stub, defaults: defaults)
        await model.reload()
        #expect(await found("breads for a weekend", in: model) == [article.id])
        #expect(await found("large ship at sea", in: model) == [shot.id])
        defaults.set(false, forKey: WordMeaning.settingKey)
        #expect(await found("large ship on water", in: model) == [])
    }

    @Test func wordsInAPageAreFoundAfterTheSavesOwn() async throws {
        var links: [UUID] = []
        for number in 0..<7 {
            let link = try await store.create(Item(type: .link, title: "Page \(number)"))
            try store.keepPageWords("Everyone mentions marmalade" + (number == 3 ? " and zeppelins" : ""), of: link.id)
            links.append(link.id)
        }
        let note = try await store.create(Item(type: .note, text: "Marmalade"))
        try index.sync()
        let words = try index.searchWords("marmalade")
        #expect(words.saves == [note.id] && Set(words.pages) == Set(links))
        #expect(try index.search("zeppelins") == [links[3]], "Also for other apps, over MCP")
        let model = LibraryModel(store: store, index: index)
        await model.reload()
        let all = await found("marmalade", in: model)
        #expect(all?.first == note.id && Set(all ?? []) == Set(links + [note.id]) && all?.count == 8)
    }

    // MARK: - Pages

    private func fillPages(_ read: @escaping Summaries.PageReader) async throws {
        let pages = PageBackfill.make(store: store, defaults: defaults, read: read)
        pages.update(with: try store.allItems())
        while let task = pages.task { await task.value }
        pages.stop()
    }

    @Test func olderLinksAreReadOnce() async throws {
        let source = ItemSource(url: URL(string: "https://example.com/a")), before = Date.now.addingTimeInterval(-3_600)
        let old = try await store.create(Item(type: .link, source: source, createdAt: before))
        let new = try await store.create(Item(type: .link, source: source)), note = try await store.create(Item(type: .note, text: "A", createdAt: before))
        try await fillPages { _ in throw URLError(.timedOut) }
        #expect(store.pageWords(of: old.id) == nil, "Left for next time")
        let calls = OSAllocatedUnfairLock(initialState: 0)
        for _ in 0..<2 { try await fillPages { _ in calls.withLock { $0 += 1 }; return "" } }
        #expect(calls.withLock { $0 } == 1)
        #expect(store.pageWords(of: old.id) == "" && store.pageWords(of: new.id) == nil && store.pageWords(of: note.id) == nil)
    }

    // MARK: - The model itself

    nonisolated private static var words: URL? { Bundle.main.url(forResource: "SearchModel", withExtension: nil)?.appending(path: "words.bin") }

    /// What Google's own code makes of these.
    @Test(.enabled(if: words != nil, "Run scripts/get-search-model")) func cutsTextAsTheModelExpects() throws {
        let words = try SearchModelWords(contentsOf: #require(Self.words))
        let known: [String: [Int]] = [
            "A quiet reading corner, with two chairs": [236776, 12010, 6013, 9895, 236764, 607, 1156, 25794],
            "cafe\u{301} and café": [101727, 238288, 532, 33443],
            "東京の夜景 🌅": [31414, 236945, 238978, 238435, 236743, 246966],
            "  two  spaces\n\ttab": [138, 13498, 138, 35220, 107, 255968, 4823],
            "": [],
        ]
        for (text, numbers) in known { #expect(words.encode(text: text, addSpecialTokens: false) == numbers, "\(text)") }
        #expect(words.decode(tokenIds: known["  two  spaces\n\ttab"]!, skipSpecialTokens: true) == "  two  spaces\n\ttab")
    }

    @Test(.enabled(if: SearchModel.shared != nil, "Run scripts/get-search-model")) func theModelTellsSubjectsApart() async throws {
        let model = try #require(SearchModel.shared)
        let parts = ["Knead the dough, let it rise overnight and bake it in a hot pot.", "A survey of coral reefs in warming seas."]
        let found = try await model.meanings(ofWords: parts, title: "")
        for (search, right) in [("how to make a loaf at home", 0), ("ocean life in danger", 1), ("récif de corail", 1)] {
            let meaning = try await model.meaning(ofSearch: search)
            #expect(meaning.closeness(to: found[right]) > meaning.closeness(to: found[1 - right]) + 0.05, "\(search)")
        }
        // Half orange, half empty. Would fail when what takes pictures in is rounded, as the numbers then mean nothing.
        let file = folder.url.appending(path: "orange.png")
        try Fixtures.writeImage(width: 400, height: 300, to: file)
        let picture = try await model.meaning(ofPictureAt: file)
        let near = try await model.meaning(ofSearch: "a plain orange and black picture"), far = try await model.meaning(ofSearch: "a crowd of people at a concert")
        #expect(near.closeness(to: picture) > far.closeness(to: picture) + 0.05)
    }
}
