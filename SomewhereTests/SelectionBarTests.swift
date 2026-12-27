import AppKit
import Foundation
import Testing
@testable import Somewhere

@MainActor
struct SelectionBarTests {
    let folder: TemporaryFolder
    let store: LibraryStore

    init() throws {
        folder = try TemporaryFolder()
        store = LibraryStore(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory))
    }

    private func note(_ text: String, spaces: [UUID] = [], inInbox: Bool = false) async throws -> Item {
        try await store.create(Item(type: .note, text: text, spaceIDs: spaces, inInbox: inInbox, source: ItemSource(appName: "App")))
    }

    private func loaded() async -> LibraryModel {
        let model = LibraryModel(store: store)
        await model.reload()
        return model
    }

    private func settle(_ model: LibraryModel) async {
        await model.finishEdits()
        await model.reload()
    }

    // MARK: - Following the pointer

    /// The bar is centred, so opening from rest moves its buttons left under a still pointer.
    @Test func aButtonThatOpensStaysUnderThePointer() {
        let count = 5
        let grown = SelectionBarMetrics.openWidth - SelectionBarMetrics.closedWidth
        for index in 0..<count {
            let left = SelectionBarMetrics.highlightOffset(of: index)
            for x in [left, left + SelectionBarMetrics.closedWidth / 2, left + SelectionBarMetrics.closedWidth - 1] {
                #expect(SelectionBarMetrics.button(at: x, count: count, open: nil) == index)
                #expect(SelectionBarMetrics.button(at: x + grown / 2, count: count, open: index) == index)
            }
        }
    }

    @Test func movingToAnotherButtonSettlesOnIt() throws {
        let count = 5
        let width = SelectionBarMetrics.highlightOffset(of: count - 1) + SelectionBarMetrics.openWidth
        for open in 0..<count {
            for x in stride(from: 0, to: width, by: 1) {
                guard let next = SelectionBarMetrics.button(at: x, count: count, open: open) else { continue }
                #expect(SelectionBarMetrics.button(at: x, count: count, open: next) == next, "\(open) to \(next) at \(x)")
            }
            #expect(SelectionBarMetrics.button(at: width, count: count, open: open) == nil)
        }
    }

    // MARK: - Spaces

    @Test func aNewSpaceTakesTheWholeSelection() async throws {
        let ids = Set([try await note("One", inInbox: true).id, try await note("Two").id])
        let other = try await note("Three", inInbox: true).id
        let model = await loaded()
        model.createSpace(named: " Posters ", adding: ids)
        await settle(model)

        let space = try #require(model.spaces.first)
        #expect(space.name == "Posters")
        #expect(Set(model.items.filter { $0.spaceIDs == [space.id] }.map(\.id)) == ids)
        #expect(model.items.filter(\.inInbox).map(\.id) == [other])
    }

    @Test func theMenuStartsWithANewSpaceAndTicksTheOthers() async throws {
        let all = try store.createSpace(named: "All").id
        let some = try store.createSpace(named: "Some").id
        _ = try store.createSpace(named: "None")
        let ids = Set([try await note("One", spaces: [all, some]).id, try await note("Two", spaces: [all]).id])
        let model = await loaded()
        model.section = .all

        var isNaming = false
        func menu() -> NSMenu { SelectionSpaceMenu.make(for: ids, in: model) { isNaming = true } }
        #expect(menu().items.map(\.title) == ["New Space", "", "All", "Some", "None"])
        #expect(menu().items.dropFirst(2).map(\.state) == [.on, .mixed, .off])

        menu().performActionForItem(at: 0)
        #expect(isNaming)

        // One that only some are in takes the rest, and one they are all in lets them go.
        menu().performActionForItem(at: 3)
        #expect(ids.allSatisfy { model.cardNotes.note(on: $0)?.text == "Added to Some" })
        menu().performActionForItem(at: 2)
        #expect(ids.allSatisfy { model.cardNotes.note(on: $0)?.text == "Removed from All" })
        await settle(model)
        #expect(model.items.allSatisfy { $0.spaceIDs == [some] })
    }
}
