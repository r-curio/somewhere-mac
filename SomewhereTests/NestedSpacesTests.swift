import Foundation
import Testing
@testable import Somewhere

/// Nesting, icons and colours as they are kept on disk.
@MainActor
struct NestedSpacesTests {
    let folder: TemporaryFolder
    let store: LibraryStore

    init() throws {
        folder = try TemporaryFolder()
        store = LibraryStore(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory))
    }

    private var spaces: URL { store.rootURL.appending(path: "Spaces", directoryHint: .isDirectory) }
    private func file(_ id: UUID) -> URL { spaces.appending(path: "\(id.uuidString).json") }

    private func names() throws -> [String] {
        try store.allSpaces().map { $0.parentID == nil ? $0.name : "- \($0.name)" }
    }

    private func contents() throws -> [String: Data] {
        try FileManager.default.contentsOfDirectory(at: spaces, includingPropertiesForKeys: nil)
            .reduce(into: [:]) { $0[$1.lastPathComponent] = try Data(contentsOf: $1) }
    }

    private func writeRaw(_ id: UUID, _ fields: [String: Any]) throws {
        try FileManager.default.createDirectory(at: spaces, withIntermediateDirectories: true)
        let dates = ["createdAt": "2025-12-06T05:46:40Z", "modifiedAt": "2025-12-06T05:46:40Z"]
        let json = fields.merging(dates) { first, _ in first }.merging(["id": id.uuidString]) { first, _ in first }
        try JSONSerialization.data(withJSONObject: json).write(to: file(id))
    }

    private func model() throws -> LibraryModel {
        LibraryModel(store: store, defaults: try #require(UserDefaults(suiteName: "SomewhereTests-\(UUID().uuidString)")))
    }

    // MARK: - Older and newer libraries

    @Test func olderSpacesOpenUnchanged() async throws {
        let first = UUID(), second = UUID(), third = UUID()
        try writeRaw(first, ["schemaVersion": 1, "name": "From version 1"])
        try writeRaw(second, ["schemaVersion": 2, "name": "Second", "position": 1])
        try writeRaw(third, ["schemaVersion": 2, "name": "First", "position": 0.5])
        let save = try await store.create(Item(type: .note, text: "Kept", spaceIDs: [second], inInbox: false))
        let before = try contents()

        #expect(try names() == ["First", "Second", "From version 1"])
        let model = try model()
        await model.reload()
        #expect(model.items == [save])
        #expect(model.spaceCounts == [second: 1])
        #expect(try contents() == before, "Reading must not write")

        // An edit rewrites that one file, at the new version.
        try store.editSpace(second) { $0.icon = "book-6-fill" }
        let after = try contents()
        #expect(before.keys.filter { before[$0] != after[$0] } == ["\(second.uuidString).json"])
        let json = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: file(second))) as? [String: Any])
        #expect(json["schemaVersion"] as? Int == 3)
        #expect(json["position"] as? Double == 1)
    }

    @Test func aSpaceFromANewerSomewhereIsLeftAlone() throws {
        let newer = UUID()
        try writeRaw(newer, ["schemaVersion": 4, "name": "Newer"])
        let before = try contents()
        #expect(throws: LibraryError.self) { try store.editSpace(newer) { $0.name = "Changed" } }
        #expect(try store.allSpaces().isEmpty)
        #expect(try contents() == before)
    }

    @Test func looksThisVersionDoesNotKnowAreKept() throws {
        let id = UUID()
        try writeRaw(id, ["schemaVersion": 3, "name": "Newer look", "icon": "from-the-future", "colour": "ultraviolet"])
        try store.editSpace(id) { $0.name = "Renamed" }
        let space = try store.space(id: id)
        #expect(space.icon == "from-the-future")
        #expect(space.colour == "ultraviolet")
    }

    // MARK: - Moving

    @Test func nestingWritesOnlyTheMovedSpace() throws {
        let a = try store.createSpace(named: "A"), b = try store.createSpace(named: "B")
        try store.createSpace(named: "C")
        let before = try contents()
        try store.moveSpace(id: b.id, into: a.id, to: 0)
        let after = try contents()
        #expect(before.keys.filter { before[$0] != after[$0] } == ["\(b.id.uuidString).json"])
        #expect(try names() == ["A", "- B", "C"])
    }

    @Test func reordersAtBothLevels() throws {
        let a = try store.createSpace(named: "A"), b = try store.createSpace(named: "B")
        let one = try store.createSpace(named: "1"), two = try store.createSpace(named: "2")
        try store.moveSpace(id: one.id, into: a.id, to: 0)
        try store.moveSpace(id: two.id, into: a.id, to: 1)
        #expect(try names() == ["A", "- 1", "- 2", "B"])
        try store.moveSpace(id: two.id, into: a.id, to: 0)
        try store.moveSpace(id: b.id, to: 0)
        #expect(try names() == ["B", "A", "- 2", "- 1"])
        try store.moveSpace(id: one.id, into: nil, to: 1)
        #expect(try names() == ["B", "1", "A", "- 2"])
    }

    @Test func aMoveThatWouldNestTwiceDoesNothing() throws {
        let a = try store.createSpace(named: "A"), b = try store.createSpace(named: "B"), c = try store.createSpace(named: "C")
        try store.moveSpace(id: b.id, into: a.id, to: 0)
        let before = try contents()
        try store.moveSpace(id: a.id, into: c.id, to: 0)
        try store.moveSpace(id: c.id, into: b.id, to: 0)
        #expect(try contents() == before)
    }

    /// Two Macs each nest one Space inside the other; after the sync both files name the other.
    @Test func twoMacsNestingIntoEachOtherHideNothing() async throws {
        let a = try store.createSpace(named: "A"), b = try store.createSpace(named: "B")
        let original = try Data(contentsOf: file(b.id))
        try store.moveSpace(id: b.id, into: a.id, to: 0)
        let fromFirstMac = try Data(contentsOf: file(b.id))
        try original.write(to: file(b.id))
        try store.moveSpace(id: a.id, into: b.id, to: 0)
        try fromFirstMac.write(to: file(b.id))

        #expect(try store.space(id: a.id).parentID == b.id)
        #expect(try store.space(id: b.id).parentID == a.id)
        #expect(Set(try names()) == ["A", "B"])
        let model = try model()
        await model.reload()
        #expect(model.listedSpaces.count == 2)

        // Moving one settles it, whether it goes inside the other or stays at the top.
        let files = try contents()
        try store.moveSpace(id: b.id, into: a.id, to: 0)
        #expect(try names() == ["A", "- B"])
        for (name, data) in files { try data.write(to: spaces.appending(path: name)) }
        let first = try #require(try store.allSpaces().first)
        try store.moveSpace(id: first.id, to: 1)
        #expect(Set(try names()) == ["A", "B"])
        #expect(try store.allSpaces().last?.id == first.id)
    }

    // MARK: - What a Space shows

    @Test func aSpaceShowsTheSavesOfTheSpacesInsideIt() async throws {
        let parent = try store.createSpace(named: "Parent"), other = try store.createSpace(named: "Other")
        let one = try store.createSpace(named: "1"), two = try store.createSpace(named: "2")
        try store.moveSpace(id: one.id, into: parent.id, to: 0)
        try store.moveSpace(id: two.id, into: parent.id, to: 1)
        for (text, ids) in [
            ("own", [parent.id]), ("one", [one.id]), ("both", [one.id, two.id]),
            ("parent and one", [parent.id, one.id]), ("other", [other.id]),
        ] {
            try await store.create(Item(type: .note, text: text, spaceIDs: ids, inInbox: false))
        }
        let inParent: Set = ["own", "one", "both", "parent and one"]

        let model = try model()
        await model.reload()
        #expect(Set(model.items(in: .space(parent.id)).compactMap(\.text)) == inParent)
        #expect(Set(model.items(in: .space(one.id)).compactMap(\.text)) == ["one", "both", "parent and one"])
        #expect(model.spaceCounts == [parent.id: 4, one.id: 3, two.id: 1, other.id: 1], "Each save counts once")
        #expect(Set(try store.items(inSpace: parent.id).compactMap(\.text)) == inParent)

        model.section = .all
        model.query.spaceIDs = [parent.id]
        #expect(Set(model.visibleItems.compactMap(\.text)) == inParent)
        #expect(model.query.spaceIDs == [parent.id], "The filter still names the one chosen")
    }

    // MARK: - Deleting

    @Test func deletingASpaceDeletesTheOnesInsideAndKeepsTheirSaves() async throws {
        let a = try store.createSpace(named: "A"), b = try store.createSpace(named: "B")
        try store.createSpace(named: "C")
        let one = try store.createSpace(named: "1"), two = try store.createSpace(named: "2")
        try store.moveSpace(id: one.id, into: b.id, to: 0)
        try store.moveSpace(id: two.id, into: b.id, to: 1)
        let saves = [
            try await store.create(Item(type: .note, text: "In B", spaceIDs: [b.id], inInbox: false)),
            try await store.create(Item(type: .note, text: "In 1", spaceIDs: [one.id], inInbox: false)),
        ]

        try store.delete(spaceID: b.id)
        #expect(try names() == ["A", "C"])
        #expect(Set(try store.allItems().map(\.id)) == Set(saves.map(\.id)))
        #expect(try store.item(id: saves[1].id).spaceIDs == [one.id])
        #expect(try store.space(id: a.id).name == "A")
    }

    /// Deep's file names Middle, which another Mac put inside Top, so Deep shows at the top level.
    /// Deleting Top deletes Middle, and must not take Deep with it.
    @Test func deletingASpaceLeavesOnesShownOutsideIt() throws {
        let top = UUID(), middle = UUID(), deep = UUID(), waiting = UUID(), unsynced = UUID()
        try writeRaw(top, ["schemaVersion": 3, "name": "Top", "position": 0])
        try writeRaw(middle, ["schemaVersion": 3, "name": "Middle", "position": 0, "parentID": top.uuidString])
        try writeRaw(deep, ["schemaVersion": 3, "name": "Deep", "position": 1, "parentID": middle.uuidString])
        try writeRaw(waiting, ["schemaVersion": 3, "name": "Waiting", "position": 2, "parentID": unsynced.uuidString])
        #expect(try names() == ["Top", "- Middle", "Deep", "Waiting"])
        try store.delete(spaceID: top)
        #expect(try names() == ["Deep", "Waiting"])
        // Its parent may still be on its way from the other Mac.
        #expect(try store.space(id: waiting).parentID == unsynced)
    }

    @Test func deletingOneOfThreeInARingLeavesTheOthers() throws {
        let a = UUID(), b = UUID(), c = UUID()
        try writeRaw(a, ["schemaVersion": 3, "name": "A", "position": 0, "parentID": b.uuidString])
        try writeRaw(b, ["schemaVersion": 3, "name": "B", "position": 1, "parentID": c.uuidString])
        try writeRaw(c, ["schemaVersion": 3, "name": "C", "position": 2, "parentID": a.uuidString])
        try store.delete(spaceID: a)
        #expect(try names() == ["B", "C"])
    }

    @Test func deletingASpaceWhileInOneInsideItOpensAll() async throws {
        let a = try store.createSpace(named: "A"), b = try store.createSpace(named: "B")
        try store.moveSpace(id: b.id, into: a.id, to: 0)
        let model = try model()
        await model.reload()
        model.section = .space(b.id)
        model.deleteSpace(a.id)
        #expect(model.section == .all)
        #expect(model.spaces.isEmpty)
        await model.finishEdits()
        #expect(try store.allSpaces().isEmpty)
    }

    @Test func movingOneOfThreeInARingLeavesTheOthers() throws {
        let a = UUID(), b = UUID(), c = UUID()
        try writeRaw(a, ["schemaVersion": 3, "name": "A", "position": 0, "parentID": b.uuidString])
        try writeRaw(b, ["schemaVersion": 3, "name": "B", "position": 1, "parentID": c.uuidString])
        try writeRaw(c, ["schemaVersion": 3, "name": "C", "position": 2, "parentID": a.uuidString])
        try store.moveSpace(id: a, to: 2)
        #expect(try names() == ["B", "C", "A"])
    }

    // MARK: - The sidebar

    @Test func collapsingOverTheOpenSpaceOpensItsParent() async throws {
        let a = try store.createSpace(named: "A"), b = try store.createSpace(named: "B")
        try store.moveSpace(id: b.id, into: a.id, to: 0)
        let model = try model()
        await model.reload()
        model.section = .space(b.id)
        model.setCollapsed(a.id, true)
        #expect(model.section == .space(a.id))
    }

    @Test func collapsedSpacesAreRemembered() async throws {
        let a = try store.createSpace(named: "A"), b = try store.createSpace(named: "B")
        try store.moveSpace(id: b.id, into: a.id, to: 0)
        let suite = "SomewhereTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let model = LibraryModel(store: store, defaults: defaults)
        await model.reload()
        #expect(model.listedSpaces.map(\.name) == ["A", "B"])
        model.setCollapsed(a.id, true)
        #expect(model.listedSpaces.map(\.name) == ["A"])

        let later = LibraryModel(store: store, defaults: defaults)
        await later.reload()
        #expect(later.listedSpaces.map(\.name) == ["A"])
        later.setCollapsed(a.id, false)
        #expect(later.listedSpaces.map(\.name) == ["A", "B"])
    }
}
