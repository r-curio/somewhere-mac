import AppKit
import KeyboardShortcuts
import Testing
import UniformTypeIdentifiers
@testable import Somewhere

@MainActor
struct SavePileTests {
    private let pile = SavePile.standard

    @Test func everyPictureIsInTheApp() {
        let pictures = pile.cards.compactMap(\.picture)
        #expect(pictures.count == 4)
        #expect(pictures.allSatisfy { FileManager.default.fileExists(atPath: $0.url.path) })
    }

    @Test func itShowsOneOfEachKindOfCard() {
        let contents = pile.cards.map { CardContent(item: $0.item, aspectRatio: $0.picture?.aspectRatio) }
        #expect(contents.filter { if case .picture = $0 { true } else { false } }.count == 4)
        #expect(contents.contains { if case .note = $0 { true } else { false } })
        #expect(contents.contains(.quote("Less, but better", speaker: "Dieter Rams")))
        #expect(contents.contains(.highlight("White space is to be regarded as an active element", source: "The New Typography")))
        #expect(contents.contains(.colour("#2F5D50")))
    }

    @Test func atRestEveryCardIsInsideThePile() {
        for card in pile.cards {
            #expect(abs(card.foot.x) + card.size.width / 2 <= SavePile.size.width / 2, "\(card.id)")
            #expect(card.foot.y >= 0 && card.foot.y + card.size.height <= SavePile.size.height, "\(card.id)")
        }
    }

    @Test func aPointerFarAwayMovesNothing() {
        for card in pile.cards {
            #expect(SavePile.push(on: card, from: nil) == SavePile.Push())
            let far = CGPoint(x: card.centre.x + SavePile.reach, y: card.centre.y)
            #expect(SavePile.push(on: card, from: far) == SavePile.Push())
            #expect(SavePile.push(on: card, from: card.centre) == SavePile.Push())
        }
    }

    @Test func cardsGiveWayFromThePointerAndTurnAsTheyGo() {
        let card = pile.cards[0]
        let fromLeft = SavePile.push(on: card, from: CGPoint(x: card.centre.x - 46, y: card.centre.y))
        #expect(abs(fromLeft.offset.width - SavePile.force * 0.8) < 0.001)
        #expect(fromLeft.offset.height == 0)
        #expect(abs(fromLeft.turn - fromLeft.offset.width * SavePile.turn) < 0.001)
        let fromRight = SavePile.push(on: card, from: CGPoint(x: card.centre.x + 46, y: card.centre.y))
        #expect(fromRight.offset.width == -fromLeft.offset.width)
        #expect(fromRight.turn == -fromLeft.turn)
    }

    @Test func theyHardlySinkOntoTheTitle() {
        let card = pile.cards[0]
        let up = SavePile.push(on: card, from: CGPoint(x: card.centre.x, y: card.centre.y + 46))
        let down = SavePile.push(on: card, from: CGPoint(x: card.centre.x, y: card.centre.y - 46))
        #expect(up.offset.height < 0)
        #expect(abs(down.offset.height + up.offset.height * SavePile.sink) < 0.001)
    }
}

@MainActor
struct EmptySceneTests {
    private let rest = EmptyScene.Pose()
    private let sheet = CGSize(width: 1184, height: 828)

    private var scenes: [EmptyScene] {
        [.pile, .filed, .favorites, .tags, .trash, .room(size: sheet)]
    }

    private func saves(in scene: EmptyScene) -> [EmptyScene.Piece] { scene.pieces.filter(\.isSave) }

    @Test func everyPlaceButASpaceHasItsOwnScene() {
        for kind in [EmptyScene.Kind.pile, .filed, .favorites, .tags, .trash] {
            #expect(EmptyScene.standard(kind)?.kind == kind)
        }
        #expect(EmptyScene.standard(.space) == nil)
        #expect(EmptyScene.room(size: sheet).kind == .space)
    }

    @Test func piecesAreNumberedFromTheBackAndAnswerOneForOne() {
        for scene in scenes {
            #expect(scene.pieces.map(\.id) == Array(scene.pieces.indices), "\(scene.kind)")
            #expect(scene.poses(pointer: nil).count == scene.pieces.count, "\(scene.kind)")
            #expect(scene.poses(pointer: CGPoint(x: 100, y: 100)).count == scene.pieces.count, "\(scene.kind)")
        }
    }

    @Test func thePileIsTheOneSavePileLaysOut() {
        let cards = SavePile.standard.cards
        #expect(EmptyScene.pile.size == SavePile.size)
        #expect(EmptyScene.pile.pieces.map(\.centre) == cards.map(\.centre))
        #expect(EmptyScene.pile.pieces.map(\.tilt) == cards.map(\.tilt))
        let pointer = CGPoint(x: 380, y: 220)
        let pushes = cards.map { SavePile.push(on: $0, from: pointer) }
        #expect(EmptyScene.pile.poses(pointer: pointer).map(\.offset) == pushes.map(\.offset))
        #expect(EmptyScene.pile.poses(pointer: pointer).map(\.turn) == pushes.map(\.turn))
    }

    @Test func atRestEveryPieceIsInsideItsScene() {
        for scene in [EmptyScene.filed, .favorites, .tags, .trash] {
            for piece in scene.pieces {
                #expect(piece.centre.x - piece.size.width / 2 >= 0 && piece.centre.x + piece.size.width / 2 <= scene.size.width, "\(scene.kind) \(piece.id)")
                #expect(piece.centre.y - piece.size.height / 2 >= 0 && piece.centre.y + piece.size.height / 2 <= scene.size.height, "\(scene.kind) \(piece.id)")
            }
        }
    }

    @Test func withThePointerAwayOnlyFavoritesIsNotAtRest() {
        for scene in scenes where scene.kind != .favorites {
            #expect(scene.poses(pointer: nil).allSatisfy { $0 == rest }, "\(scene.kind)")
        }
    }

    // MARK: Unsorted

    @Test func unsortedFilesEverySaveUnderASpaceThatCountsThem() {
        let scene = EmptyScene.filed
        var filed = 0
        for piece in scene.pieces {
            if case .space(_, _, let count) = piece.content {
                // The saves of a Space come just before its name, and stand above it.
                let above = scene.pieces[(piece.id - count)..<piece.id]
                #expect(above.allSatisfy { $0.isSave && $0.centre.x == piece.centre.x && $0.centre.y < piece.centre.y })
                #expect(piece.entry == rest, "names are there from the start")
                filed += count
            } else {
                #expect(piece.tilt == 0, "filed saves stand straight")
            }
        }
        #expect(filed == saves(in: scene).count)
        #expect(filed == 7)
    }

    @Test func unsortedStartsAsALoosePileInTheMiddle() {
        let scene = EmptyScene.filed
        for piece in saves(in: scene) {
            let start = CGPoint(x: piece.centre.x + piece.entry.offset.width, y: piece.centre.y + piece.entry.offset.height)
            #expect(abs(start.x - scene.size.width / 2) <= 150, "\(piece.id)")
            #expect(start.y - piece.size.height / 2 >= 0 && start.y + piece.size.height / 2 <= scene.size.height, "\(piece.id)")
            #expect(piece.entry.turn != 0, "\(piece.id)")
        }
    }

    @Test func thePointerKnocksFiledSavesOutOfLineButNotTheNames() {
        let scene = EmptyScene.filed
        let save = saves(in: scene)[1]
        let poses = scene.poses(pointer: CGPoint(x: save.centre.x - 40, y: save.centre.y))
        #expect(poses[save.id].offset.width > 0)
        #expect(poses[save.id].turn > 0)
        for piece in scene.pieces where !piece.isSave {
            #expect(poses[piece.id] == rest)
        }
    }

    // MARK: Favorites

    @Test func theMiddleSaveWearsTheStarUntilThePointerComes() {
        let scene = EmptyScene.favorites
        let poses = scene.poses(pointer: nil)
        #expect(poses.filter(\.isStarred).count == 1)
        #expect(poses[EmptyScene.Favorites.home].isStarred)
        #expect(scene.pieces[EmptyScene.Favorites.home].centre.x == scene.size.width / 2)
    }

    @Test func theSaveNearestThePointerTakesTheStar() {
        let scene = EmptyScene.favorites
        for piece in scene.pieces {
            let poses = scene.poses(pointer: piece.centre)
            #expect(poses.filter(\.isStarred).count == 1)
            let chosen = poses[piece.id]
            #expect(chosen.isStarred && chosen.isForward && chosen.wash == 0)
            #expect(chosen.offset.height < 0 && chosen.scale > 1)
            #expect(chosen.turn == -piece.tilt, "it stands straight")
            for other in scene.pieces where other.id != piece.id {
                #expect(!poses[other.id].isStarred && poses[other.id].wash > 0 && poses[other.id].scale < 1)
            }
        }
    }

    // MARK: Tags

    @Test func eachTagCountsTheSavesThatCarryIt() {
        let scene = EmptyScene.tags
        let rows = scene.pieces.filter(\.isTag)
        #expect(rows.count == 4)
        for row in rows {
            guard case .tag(let name, let count) = row.content else { continue }
            #expect(row.tags == [name])
            #expect(saves(in: scene).filter { $0.tags.contains(name) }.count == count, "\(name)")
        }
        #expect(saves(in: scene).allSatisfy { !$0.tags.isEmpty })
    }

    @Test func pointingAtATagBringsItsSavesForward() {
        let scene = EmptyScene.tags
        for row in scene.pieces.filter(\.isTag) {
            let poses = scene.poses(pointer: row.centre)
            #expect(poses[row.id].isLit)
            for other in scene.pieces.filter(\.isTag) where other.id != row.id {
                #expect(poses[other.id] == rest)
            }
            for save in saves(in: scene) {
                let pose = poses[save.id]
                if save.tags.contains(row.tags[0]) {
                    #expect(pose.isForward && pose.offset.height < 0 && pose.wash == 0 && pose.turn == -save.tilt)
                } else {
                    #expect(!pose.isForward && pose.offset.height > 0 && pose.wash > 0)
                }
            }
        }
    }

    @Test func pointingAtASaveLightsItsTags() {
        let scene = EmptyScene.tags
        // The poster, near its top, where nothing lies over it.
        let poster = scene.pieces[0]
        let poses = scene.poses(pointer: CGPoint(x: poster.centre.x, y: poster.centre.y - 90))
        #expect(poses[poster.id].isForward && poses[poster.id].offset.height < 0)
        #expect(poster.tags.count == 3)
        for row in scene.pieces.filter(\.isTag) {
            #expect(poses[row.id].isLit == poster.tags.contains(row.tags[0]))
        }
        for save in saves(in: scene) where save.id != poster.id {
            #expect(poses[save.id] == rest, "the others stay as they are")
        }
    }

    @Test func whereSavesOverlapTheOneOnTopAnswers() {
        let scene = EmptyScene.tags
        // The film lies over the poster's right side.
        let film = scene.pieces[2]
        let poses = scene.poses(pointer: CGPoint(x: film.centre.x - 60, y: film.centre.y))
        #expect(scene.pieces[0].holds(CGPoint(x: film.centre.x - 60, y: film.centre.y)))
        #expect(poses[film.id].isForward)
        #expect(poses[0] == rest)
    }

    // MARK: Trash

    @Test func trashHoldsBlankSheetsThatDriftFromThePointer() {
        let scene = EmptyScene.trash
        #expect(scene.pieces.count == 3)
        #expect(scene.pieces.allSatisfy { if case .sheet = $0.content { true } else { false } })
        let sheet = scene.pieces[0]
        let poses = scene.poses(pointer: CGPoint(x: sheet.centre.x + 50, y: sheet.centre.y))
        #expect(poses[sheet.id].offset.width < 0)
        #expect(poses[sheet.id].turn < 0)
    }

    // MARK: A Space

    @Test(arguments: [CGSize(width: 1184, height: 828), CGSize(width: 960, height: 700), CGSize(width: 1600, height: 1000)])
    func aSpaceKeepsItsSavesAtTheEdgesAndItsMiddleClear(size: CGSize) {
        let scene = EmptyScene.room(size: size)
        #expect(scene.size == size)
        #expect(scene.pieces.count == 6)
        #expect(scene.pieces.filter { $0.centre.x < size.width / 2 }.count == 3)
        for piece in scene.pieces {
            let isLeading = piece.centre.x < size.width / 2
            let reach = isLeading ? piece.centre.x + piece.size.width / 2 : size.width - (piece.centre.x - piece.size.width / 2)
            #expect(reach > 0 && reach <= EmptyScene.Room.peek, "\(piece.id) shows, and no further in than the title allows")
            // Before it arrives it is out of sight, on its own side.
            let start = piece.centre.x + piece.entry.offset.width
            #expect(isLeading ? start + piece.size.width / 2 < 0 : start - piece.size.width / 2 > size.width, "\(piece.id)")
            #expect((0...size.height).contains(piece.centre.y))
        }
    }

    @Test func savesLeanInTowardThePointerAndStopShortOfIt() {
        let scene = EmptyScene.room(size: sheet)
        let poster = scene.pieces[1]
        var last: CGFloat = 0
        for distance in [400.0, 300, 200, 100] {
            let pose = scene.poses(pointer: CGPoint(x: poster.centre.x + distance, y: poster.centre.y))[poster.id]
            #expect(pose.offset.width > last, "nearer pulls further")
            #expect(pose.offset.width < distance, "never under the pointer")
            #expect(pose.offset.height == 0)
            last = pose.offset.width
        }
        let far = scene.poses(pointer: CGPoint(x: poster.centre.x + EmptyScene.Room.reach, y: poster.centre.y))
        #expect(far[poster.id] == rest)
        // It straightens as it comes, and never turns past upright.
        let close = scene.poses(pointer: CGPoint(x: poster.centre.x + 135, y: poster.centre.y))[poster.id]
        #expect(close.turn < 0 && close.turn >= -poster.tilt)
        #expect(abs(close.turn) > abs(far[poster.id].turn))
    }
}

@MainActor
struct EmptyPlaceLayoutTests {
    private func used(_ layout: EmptyPlaceLayout) -> CGFloat {
        layout.art.height + layout.titleStyle.leading + SomewhereControlSize.regular.height + layout.gap * 2
    }

    @Test func fullSizeMatchesTheBoard() {
        // The sheet below the toolbar, as drawn.
        let layout = EmptyPlaceLayout.firstSave(size: CGSize(width: 1184, height: 828))
        #expect(layout.scale == 1)
        #expect(layout.gap == SomewhereSpacing.s6)
        #expect(layout.titleStyle == .display)
        // Centred, with as much above the pile as below the buttons.
        #expect(layout.artOrigin.x == (1184 - SavePile.size.width) / 2)
        #expect(layout.artOrigin.y == (828 - used(layout)) / 2)
        #expect(layout.scenePoint(layout.artOrigin) == .zero)
    }

    @Test(arguments: [CGSize(width: 420, height: 336), CGSize(width: 420, height: 900), CGSize(width: 1400, height: 336), CGSize(width: 700, height: 560)])
    func everythingFits(size: CGSize) {
        let layout = EmptyPlaceLayout.firstSave(size: size)
        #expect(layout.scale > 0.3)
        #expect(used(layout) + SomewhereSpacing.s4 * 2 <= size.height + 0.01)
        #expect(layout.art.width <= size.width - LibraryMetrics.contentPadding * 2 + 0.01)
        let style = layout.titleStyle
        let title = NSAttributedString(string: EmptyPlaceLayout.firstSaveTitle, attributes: [.font: style.nsFont, .kern: style.trackingPoints])
        #expect(title.size().width <= size.width - LibraryMetrics.contentPadding * 2 + 1)
    }

    @Test(arguments: [CGSize(width: 1184, height: 828), CGSize(width: 420, height: 336), CGSize(width: 420, height: 900), CGSize(width: 1400, height: 336), CGSize(width: 700, height: 560)])
    func aSceneAndItsWordsFitWithNoButtons(size: CGSize) {
        let places: [(EmptyScene, [String])] = [(.filed, ["All sorted", "Nothing left in Unsorted"]), (.favorites, ["No favorites yet"]), (.tags, ["No tags yet"]), (.trash, ["Trash is empty"])]
        for (scene, titles) in places {
            let layout = EmptyPlaceLayout(size: size, scene: scene, titles: titles)
            let words = layout.titleStyle.leading * CGFloat(titles.count)
            #expect(layout.scale > 0.2 && layout.scale <= scene.kind.fullScale, "\(scene.kind)")
            #expect(layout.art.height + words + layout.gap * 3 <= size.height + 0.01, "\(scene.kind)")
            #expect(layout.art.width <= size.width - LibraryMetrics.contentPadding * 2 + 0.01, "\(scene.kind)")
            // Centred, with as much above the scene as below the words.
            #expect(abs(layout.artOrigin.y - (size.height - layout.art.height - words - layout.gap) / 2) < 0.01, "\(scene.kind)")
            #expect(layout.scenePoint(layout.artOrigin) == .zero)
            for title in titles {
                let width = NSAttributedString(string: title, attributes: [.font: layout.titleStyle.nsFont, .kern: layout.titleStyle.trackingPoints]).size().width
                #expect(width <= size.width - LibraryMetrics.contentPadding * 2 + 1, "\(title)")
            }
        }
    }

    @Test func theQuietPlacesAreDrawnSmallerThanThePile() {
        let size = CGSize(width: 1184, height: 828)
        #expect(EmptyPlaceLayout(size: size, scene: .trash, titles: ["Trash is empty"]).scale == EmptyScene.Kind.trash.fullScale)
        #expect(EmptyPlaceLayout(size: size, scene: .filed, titles: ["All sorted", "Nothing left in Unsorted"]).scale == EmptyScene.Kind.filed.fullScale)
        #expect(EmptyPlaceLayout(size: size, scene: .tags, titles: ["No tags yet"]).scale == 1)
    }

    @Test func aSpaceFillsItsSheetAndShrinksWithIt() {
        let title = "Nothing here yet"
        let full = EmptyRoomLayout(size: CGSize(width: 1184, height: 828), titles: [title])
        #expect(full.scale == 1)
        #expect(full.scene == CGSize(width: 1184, height: 828))
        #expect(full.titleStyle == .display)
        #expect(full.scenePoint(CGPoint(x: 10, y: 20)) == CGPoint(x: 10, y: 20))

        for size in [CGSize(width: 480, height: 700), CGSize(width: 960, height: 350), CGSize(width: 420, height: 336)] {
            let small = EmptyRoomLayout(size: size, titles: [title])
            #expect(small.scale < 1 && small.scale > 0.3)
            #expect(abs(small.scene.width * small.scale - size.width) < 0.01 && abs(small.scene.height * small.scale - size.height) < 0.01)
            // The title stays between the saves waiting at each side.
            let style = small.titleStyle
            let width = NSAttributedString(string: title, attributes: [.font: style.nsFont, .kern: style.trackingPoints]).size().width
            #expect(width <= size.width - EmptyScene.Room.peek * small.scale * 2 + 1)
        }
        #expect(EmptyRoomLayout(size: .zero, titles: [title]).scenePoint(.zero) == nil)
    }
}

@MainActor
struct AddFilesTests {
    let folder: TemporaryFolder
    let store: LibraryStore

    init() throws {
        folder = try TemporaryFolder()
        store = LibraryStore(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory))
    }

    private func savedItems(count: Int) async throws -> [Item] {
        for _ in 0..<100 {
            let items = (try? store.allItems()) ?? []
            if items.count >= count { return items }
            try await Task.sleep(for: .milliseconds(50))
        }
        return try store.allItems()
    }

    @Test func savesEveryChosenFile() async throws {
        let picture = folder.url.appending(path: "poster.png"), note = folder.url.appending(path: "idea.txt")
        try Fixtures.writeImage(width: 40, height: 20, to: picture)
        try "A quiet library".write(to: note, atomically: true, encoding: .utf8)

        DropImporter.importFiles([picture, note], to: LibraryModel(store: store).importTarget(store: store))

        let items = try await savedItems(count: 2)
        #expect(Set(items.map(\.type)) == [.image, .note])
        #expect(items.allSatisfy { $0.inInbox && $0.source.bundleID == nil })
        #expect(items.first { $0.type == .note }?.text == "A quiet library")
        #expect(FileManager.default.fileExists(atPath: picture.path), "the chosen file stays where it was")
    }

    @Test func savesIntoTheSpaceBeingShown() async throws {
        let space = try store.createSpace(named: "Posters")
        let model = LibraryModel(store: store)
        await model.reload()
        #expect(model.importTarget(store: store).destination == .inbox)
        model.section = .space(space.id)
        let target = model.importTarget(store: store)
        #expect(target.destination == .space(space.id))
        #expect(target.spaceName == "Posters")

        let note = folder.url.appending(path: "idea.txt")
        try "A quiet library".write(to: note, atomically: true, encoding: .utf8)
        DropImporter.importFiles([note], to: target)
        let item = try #require(try await savedItems(count: 1).first)
        #expect(item.spaceIDs == [space.id])
        #expect(!item.inInbox)
    }

    @Test func thePickerOffersWhatSomewhereCanSave() {
        for type in [UTType.png, .jpeg, .heic, .gif, .webP, .svg, .pdf, .mpeg4Movie, .quickTimeMovie, .plainText] {
            #expect(FilePicker.contentTypes.contains { type.conforms(to: $0) }, "\(type)")
        }
        for type in [UTType.mp3, .zip, .folder] {
            #expect(!FilePicker.contentTypes.contains { type.conforms(to: $0) }, "\(type)")
        }
    }
}

@MainActor
struct ShortcutKeysTests {
    @Test func defaultScreenshotKeysReadAsSymbols() {
        #expect(SomewhereShortcut.screenshot.defaultShortcut?.description == "⌥⌘4")
    }
}

/// The window and everything that saves must agree on the library, or a debug run could save into the real one.
struct LibraryLocationTests {
    private func defaults(_ values: [String: String]) throws -> (UserDefaults, String) {
        let name = "SomewhereTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        for (key, value) in values { defaults.set(value, forKey: key) }
        return (defaults, name)
    }

    @Test(arguments: ["0", "40"])
    func fixturesNeverUseTheRealLibrary(count: String) throws {
        let (defaults, name) = try defaults(["SomewhereFixtureItems": count])
        defer { defaults.removePersistentDomain(forName: name) }
        let root = try LibraryStore.currentRootURL(defaults: defaults)
        #expect(root.lastPathComponent == "SomewhereFixtures-\(count)")
        #expect(root.path.hasPrefix(FileManager.default.temporaryDirectory.path))
        #expect(LibraryStore.fixtureCount(defaults: defaults) == Int(count))
    }

    @Test func aChosenFolderWins() throws {
        let (defaults, name) = try defaults(["SomewhereFixtureItems": "40", "SomewhereLibraryPath": "/tmp/Somewhere"])
        defer { defaults.removePersistentDomain(forName: name) }
        #expect(try LibraryStore.currentRootURL(defaults: defaults).path == "/tmp/Somewhere")
        #expect(LibraryStore.fixtureCount(defaults: defaults) == nil)
    }

    @Test func legacyDebugArgumentsStillIsolateSaves() throws {
        let (defaults, name) = try defaults(["NenFixtureItems": "2"])
        defer { defaults.removePersistentDomain(forName: name) }
        #expect(try LibraryStore.currentRootURL(defaults: defaults).lastPathComponent == "SomewhereFixtures-2")
        defaults.set("/tmp/legacy-test", forKey: "NenLibraryPath")
        #expect(try LibraryStore.currentRootURL(defaults: defaults).path == "/tmp/legacy-test")
        #expect(LibraryStore.fixtureCount(defaults: defaults) == nil)
    }

    @Test func otherwiseItIsTheDefaultLibrary() throws {
        let (defaults, name) = try defaults([:])
        defer { defaults.removePersistentDomain(forName: name) }
        #expect(try LibraryStore.currentRootURL(defaults: defaults) == LibraryStore.defaultRootURL())
    }

    /// Only the shared function may name the default library.
    @Test func nothingElseAsksForTheDefaultLibrary() throws {
        let app = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Somewhere")
        let files = try #require(FileManager.default.enumerator(at: app, includingPropertiesForKeys: nil))
        for case let file as URL in files where file.pathExtension == "swift" {
            if ["LibraryStore.swift", "LibraryLocation.swift"].contains(file.lastPathComponent) { continue }
            #expect(!(try String(contentsOf: file, encoding: .utf8)).contains("defaultRootURL"), "\(file.lastPathComponent)")
        }
    }
}
