import AppKit
import CoreGraphics
import Foundation
import SwiftUI
import Testing
@testable import Somewhere

struct MotionTokensTests {
    /// Longer than this and the app feels slow, however smooth it is.
    @Test func everythingIsOverInAThirdOfASecond() {
        let times = [
            SomewhereMotion.press, SomewhereMotion.quick, SomewhereMotion.fold, SomewhereMotion.peek, SomewhereMotion.arrive,
            SomewhereMotion.leave, SomewhereMotion.fade, SomewhereMotion.move,
            SomewhereMotion.shakeStep * Double(SomewhereMotion.shake.count),
        ]
        for time in times { #expect(time > 0 && time <= 1.0 / 3) }
    }

    @Test func thingsLeaveFasterThanTheyArrive() {
        #expect(SomewhereMotion.leave < SomewhereMotion.arrive)
        #expect(SomewhereMotion.press < SomewhereMotion.leave, "The pointer is answered before anything else moves")
    }

    @Test func aShakeEndsWhereItStarted() { #expect(SomewhereMotion.shake.last == 0) }
}

@MainActor
struct ConfirmationTests {
    @Test func goesBackByItself() async throws {
        let copied = Confirmation()
        #expect(!copied.isShown)
        copied.show(saying: "Copied", for: 0.01)
        #expect(copied.isShown)
        try await waitUntil { !copied.isShown }
    }

    @Test func doingItAgainStartsTheTimeOver() async throws {
        let copied = Confirmation()
        copied.show(saying: "Copied", for: 0.05)
        copied.show(saying: "Copied", for: 60)
        try await Task.sleep(for: .seconds(0.3))
        #expect(copied.isShown)
    }
}

@MainActor
struct CardNotesTests {
    @Test func theNextNoteTakesThePlaceOfTheLast() async throws {
        let notes = CardNotes(), first = UUID(), second = UUID()
        notes.show("Copied", on: [first], for: 0.05)
        #expect(notes.note(on: first)?.text == "Copied")
        #expect(notes.note(on: second) == nil)
        notes.show("Added to Favorites", icon: .starFill, on: [second], for: 60)
        #expect(notes.note(on: first) == nil)
        try await Task.sleep(for: .seconds(0.3))
        #expect(notes.note(on: second)?.text == "Added to Favorites", "The first note's end doesn't take the second away")
    }

    @Test func goAwayByThemselves() async throws {
        let notes = CardNotes(), id = UUID()
        notes.show("Copied", on: [id], for: 0.01)
        try await waitUntil { notes.note(on: id) == nil }
    }
}

@MainActor
struct CopyFeedbackTests {
    @Test func saysOnlyWhatWasCopied() throws {
        let folder = try TemporaryFolder()
        let pasteboard = NSPasteboard(name: .init("SomewhereTests.\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        let file = folder.url.appending(path: "words.txt")
        #expect(!ItemPasteboard.copyFile(at: file, to: pasteboard), "There is no such file")
        #expect(ItemPasteboard.copy("kept", to: pasteboard))
        #expect(!ItemPasteboard.copyFile(at: file, to: pasteboard))
        #expect(pasteboard.string(forType: .string) == "kept", "What was there stays when nothing takes its place")
        try Data("words".utf8).write(to: file)
        #expect(ItemPasteboard.copyFile(at: file, to: pasteboard))
        #expect(pasteboard.string(forType: .fileURL) == file.absoluteString)
    }
}

/// What the grid does as something opens over it or beside it.
@MainActor
struct OpeningMotionTests {
    private func makeModel(items count: Int) async throws -> LibraryModel {
        let items = (0..<count).map { Item(type: .note, title: "\($0)", text: String(repeating: "word ", count: 5 + $0 % 40)) }
        let model = LibraryModel { _, _ in LibrarySnapshot(items: items, spaces: [], pictures: [:]) }
        await model.reload()
        model.section = .all
        model.gridWidth = 1100
        return model
    }

    @Test func theInspectorLeavesTheCardWhereItWasClicked() async throws {
        let model = try await makeModel(items: 120)
        func frame(of id: UUID, width: CGFloat) throws -> CGRect {
            let items = model.visibleItems, layout = MasonryLayout.library(width: width, inspecting: model.inspectedID != nil)
            model.cardFrames.place(items, model.placement(of: items, in: layout))
            return try #require(model.cardFrames.frames[id])
        }
        _ = try frame(of: model.visibleItems[0].id, width: model.gridWidth)
        model.cardFrames.visible = CGRect(x: 0, y: 1500, width: 1132, height: 800)
        let id = try #require(model.cardFrames.cardToHold()?.id)
        let before = try frame(of: id, width: model.gridWidth)
        model.select(id)
        #expect(model.heldCard?.id == id)
        let narrower = model.gridWidth - LibraryMetrics.inspectorWidth
        let after = try frame(of: id, width: narrower)
        let held = try #require(model.heldCard)
        let top = held.visible(around: after, height: 800).minY
        #expect(abs((before.minY - 1500) / (800 - before.height) - (after.minY - top) / (800 - after.height)) < 0.001)
    }

    @Test func theKeyboardTakesOverFromTheCardKeptInPlace() async throws {
        let model = try await makeModel(items: 120)
        let items = model.visibleItems, layout = MasonryLayout.library(width: model.gridWidth, inspecting: model.inspectedID != nil)
        model.cardFrames.place(items, model.placement(of: items, in: layout))
        model.cardFrames.visible = CGRect(x: 0, y: 0, width: 1132, height: 800)
        let shown = items[0].id, hidden = items[100].id

        model.reveal(shown)
        #expect(model.heldCard?.id == shown, "The key that opens the inspector leaves its card where it is")
        model.reveal(items[1].id)
        #expect(model.heldCard == nil)

        model.clearSelection()
        model.heldCard = nil
        model.reveal(hidden)
        #expect(model.heldCard == nil, "The grid scrolls to one out of view by itself")
    }

    @Test func liveResizeKeepsTheSameAnchorUntilTheDragEnds() async throws {
        let model = try await makeModel(items: 120)
        let items = model.visibleItems
        let layout = MasonryLayout.library(width: model.gridWidth, inspecting: false)
        model.cardFrames.place(items, model.placement(of: items, in: layout))
        model.cardFrames.visible = CGRect(x: 0, y: 1500, width: 1132, height: 800)
        let anchor = try #require(model.cardFrames.cardToHold())
        model.beginWindowResize()
        #expect(model.heldCard == anchor)
        model.cardFrames.visible.origin.y = 1800
        try await Task.sleep(for: .seconds(SomewhereMotion.move + 0.05))
        #expect(model.heldCard == anchor)
        model.endWindowResize()
        try await waitUntil { model.heldCard == nil }
    }

    @Test func theCardIsKeptUntilLayoutSettles() async throws {
        let model = try await makeModel(items: 120)
        let items = model.visibleItems, layout = MasonryLayout.library(width: model.gridWidth, inspecting: model.inspectedID != nil)
        model.cardFrames.place(items, model.placement(of: items, in: layout))
        model.cardFrames.visible = CGRect(x: 0, y: 0, width: 1132, height: 800)
        model.select(items[0].id)
        await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
        #expect(model.heldCard != nil, "The grid may not have been laid out yet")
        try await waitUntil { model.heldCard == nil }
    }

    @Test func aSaveOpensOutOfWhereItWasClicked() async throws {
        let model = try await makeModel(items: 3)
        let ids = model.visibleItems.map(\.id)
        model.open(ids[0], from: UnitPoint(x: 0.2, y: 0.8))
        #expect(model.openedFrom == UnitPoint(x: 0.2, y: 0.8))
        model.closeItem()
        #expect(model.openedFrom == UnitPoint(x: 0.2, y: 0.8), "It goes back the way it came")
        model.open(ids[1])
        #expect(model.openedFrom == .center, "From the keyboard there is no such place")
    }
}

@MainActor
private func waitUntil(_ condition: () -> Bool) async throws {
    for _ in 0..<500 where !condition() { try await Task.sleep(for: .milliseconds(10)) }
    #expect(condition())
}
