import AppKit
import Foundation
import os
import Testing
@testable import Somewhere

struct TextRecognizerTests {
    @Test func everyRowBelongsToOnePiece() {
        #expect(TextRecognizer.pieces(height: 800) == [.init(seen: 0..<800, owned: 0..<800)])
        for height in [3_201, 6_000, 6_001, 20_000] {
            let pieces = TextRecognizer.pieces(height: height)
            #expect(pieces.first?.owned.lowerBound == 0 && pieces.last?.owned.upperBound == height)
            #expect(zip(pieces, pieces.dropFirst()).allSatisfy { $0.owned.upperBound == $1.owned.lowerBound })
            #expect(pieces.allSatisfy { $0.seen.lowerBound <= $0.owned.lowerBound && $0.seen.upperBound >= $0.owned.upperBound })
            #expect(pieces.allSatisfy { $0.seen.lowerBound >= 0 && $0.seen.upperBound <= height })
        }
    }

    @Test func readsAPicture() throws {
        let folder = try TemporaryFolder()
        let url = folder.url.appending(path: "poster.png")
        try writePicture(height: 400, words: [(150, "Summer Sale")], to: url)
        #expect(try TextRecognizer.text(inImageAt: url) == "Summer Sale")
        try Fixtures.writeImage(width: 200, height: 100, to: url)
        #expect(try TextRecognizer.text(inImageAt: url) == "")
        try Data("no".utf8).write(to: url)
        #expect(throws: (any Error).self) { try TextRecognizer.text(inImageAt: url) }
    }

    /// Vision never places a line in exactly the same spot twice. One where two pieces meet has to
    /// come out once wherever each of them puts it.
    @Test(arguments: [(2_999.0, 3_001.0), (3_001, 2_999), (2_998, 2_999), (3_001, 3_002)])
    func aLineWherePiecesMeetIsKeptOnce(first: Double, second: Double) {
        func line(_ text: String, middle: Double, x: Double = 60) -> TextRecognizer.Line {
            .init(text: text, frame: CGRect(x: x, y: middle - 25, width: 300, height: 50))
        }
        let pieces = TextRecognizer.pieces(height: 9_000)
        let found = [
            [line("Before", middle: 2_800), line("Edge", middle: first), line("Beside", middle: first, x: 600)],
            [line("Edge", middle: second), line("Beside", middle: second, x: 600), line("After", middle: 3_200)],
        ]
        let kept = zip(pieces, found).map { piece, lines in lines.filter { piece.keeps($0) } }
        #expect(TextRecognizer.joined(kept).map(\.text) == ["Before", "Edge", "Beside", "After"])
    }

    @Test(arguments: [2_900, 2_950, 2_970, 3_000, 3_080])
    func readsAFullPageScreenshotInOrder(top: Int) throws {
        let folder = try TemporaryFolder()
        let url = folder.url.appending(path: "page.png")
        try writePicture(height: 9_000, words: [(100, "First heading"), (top, "Middle section"), (8_800, "Final footer")], to: url)
        let text = try TextRecognizer.text(inImageAt: url)
        #expect(text == "First heading\nMiddle section\nFinal footer", "Read \(text.debugDescription)")
    }

    /// Black words on white, each at its distance from the top.
    private func writePicture(height: Int, words: [(Int, String)], to url: URL) throws {
        let rep = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 1_000, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ))
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor.white.setFill()
        NSRect(x: 0, y: 0, width: 1_000, height: height).fill()
        for (top, text) in words {
            let line = NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 48), .foregroundColor: NSColor.black])
            line.draw(at: NSPoint(x: 60, y: CGFloat(height - top) - line.size().height))
        }
        try #require(rep.representation(using: .png, properties: [:])).write(to: url)
    }
}

@MainActor
final class TextBackfillTests {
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

    private func run(_ texts: LibraryBackfill<String>) async throws {
        texts.update(with: try store.allItems())
        while let task = texts.task { await task.value }
    }

    @Test func readsPicturesOnceAndMakesThemFindable() async throws {
        let calls = OSAllocatedUnfairLock(initialState: 0)
        let shot = try await store.create(Item(type: .screenshot), original: picture)
        let post = try await store.create(Item(type: .post, text: "Words"), original: picture, extras: [picture])
        let link = try await store.create(Item(type: .link), original: picture)
        let note = try await store.create(Item(type: .note, text: "Words"))
        let texts = TextBackfill.make(store: store, defaults: defaults) { _ in calls.withLock { $0 += 1 }; return "Invoice" }
        try await run(texts)
        try await run(texts)

        #expect(try store.item(id: shot.id).ai.ocrText == "Invoice")
        #expect(try store.item(id: post.id).ai.ocrText == "Invoice\n\nInvoice")
        #expect(try store.item(id: link.id).ai.ocrText == nil)
        #expect(try store.item(id: note.id).ai.ocrText == nil)
        #expect(calls.withLock { $0 } == 3)

        let index = try LibraryIndex(store: store, databaseURL: folder.url.appending(path: "index.sqlite"))
        try index.sync()
        #expect(try Set(index.search("invoice")) == [shot.id, post.id])
    }

    @Test func aPictureWithoutWordsIsNotReadAgain() async throws {
        let calls = OSAllocatedUnfairLock(initialState: 0)
        let shot = try await store.create(Item(type: .image), original: picture)
        for _ in 0..<2 {
            try await run(TextBackfill.make(store: store, defaults: defaults) { _ in calls.withLock { $0 += 1 }; return "" })
        }
        #expect(try store.item(id: shot.id).ai.ocrText == "")
        #expect(calls.withLock { $0 } == 1)
    }

    @Test func aPictureThatFailsIsLeftForNextTime() async throws {
        let shot = try await store.create(Item(type: .image), original: picture)
        try await run(TextBackfill.make(store: store, defaults: defaults) { _ in throw TextRecognizer.Failure.unreadable })
        #expect(try store.item(id: shot.id).ai.ocrText == nil)
        try await run(TextBackfill.make(store: store, defaults: defaults) { _ in "Now" })
        #expect(try store.item(id: shot.id).ai.ocrText == "Now")
    }

    @Test func offReadsNothingAndTurningItOnCarriesOn() async throws {
        let shot = try await store.create(Item(type: .image), original: picture)
        defaults.set(false, forKey: TextBackfill.settingKey)
        let texts = TextBackfill.make(store: store, defaults: defaults) { _ in "Words" }
        try await run(texts)
        #expect(try store.item(id: shot.id).ai.ocrText == nil)

        defaults.set(true, forKey: TextBackfill.settingKey)
        for _ in 0..<200 where try store.item(id: shot.id).ai.ocrText == nil { try await Task.sleep(for: .milliseconds(10)) }
        #expect(try store.item(id: shot.id).ai.ocrText == "Words")
        texts.stop()
    }

    /// As when a model finishes downloading.
    @Test func looksAgainForWhatWasNotReady() async throws {
        let shot = try await store.create(Item(type: .image), original: picture)
        let isReady = OSAllocatedUnfairLock(initialState: false)
        let found = LibraryBackfill<String>(.init(
            name: "test", settingKeys: ["Test"], canRun: { isReady.withLock { $0 } }, isNeeded: { $0.title.isEmpty }, make: { _, _ in "Now" },
            save: { [store] title, id in try store.edit(itemID: id) { $0.title = title } }
        ), defaults: defaults, checkInterval: .milliseconds(20))
        found.update(with: try store.allItems())
        #expect(found.task == nil)
        isReady.withLock { $0 = true }
        for _ in 0..<500 where try store.item(id: shot.id).title.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        #expect(try store.item(id: shot.id).title == "Now")
        found.stop()
    }
}
