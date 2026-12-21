import AppKit
import KeyboardShortcuts
import Testing
import UniformTypeIdentifiers
@testable import Somewhere

struct ArchiveBoxMotionTests {
    private func pose(_ id: Int, _ motion: ArchiveBoxMotion) -> [Double]? {
        motion.pose(of: ArchiveBoxArt.Item.all[id]).map { [$0.x, $0.y, $0.yaw, $0.tilt, $0.roll, $0.curlStart, $0.curlEnd] }
    }

    private func expectClose(_ a: [Double]?, _ b: [Double], _ note: String) {
        guard let a else { Issue.record("\(note): no pose"); return }
        #expect(zip(a, b).allSatisfy { abs($0 - $1) < 0.01 }, "\(note): \(a) is not \(b)")
    }

    private func run(_ motion: inout ArchiveBoxMotion, for seconds: Double) {
        for _ in 0..<Int((seconds * 60).rounded()) { motion.advance(by: 1 / 60) }
    }

    /// Positions worked out by `design/empty-states/fall.js` at the same moments.
    @Test(arguments: [
        (0, 0.6, [23.492, -164.964, -1, 1.68, -4.013, -15.42, 15.42]),
        (1, 0.9, [31.155, -129.744, 4, -0.415, 5.453, 7.802, -10.143]),
        (4, 1.5, [25.307, -115.201, -9, 0.306, -6.284, 12.34, -12.34]),
        (5, 2.0, [33.759, -151.058, -5, 13.466, -4.634, -30.522, 24.019]),
        (6, 2.4, [97, -247.658, -30, 24.463, 11.403, -34.985, 24.985]),
        (6, 2.8, [118.442, -168.365, -30, 28.756, 11.926, -39.535, 29.535]),
        (7, 2.5, [-19.591, -367.727, -57, 26.858, -21.489, 21.692, -23.692]),
    ])
    func fallMatchesTheDesign(id: Int, time: Double, expected: [Double]) {
        var motion = ArchiveBoxMotion()
        motion.advance(by: time)
        expectClose(pose(id, motion), expected, "\(id) at \(time)")
    }

    @Test func nothingShowsBeforeItFalls() {
        let motion = ArchiveBoxMotion()
        #expect(ArchiveBoxArt.Item.all.allSatisfy { motion.pose(of: $0) == nil })
        #expect(!motion.isAtRest)
    }

    @Test func leftAloneItComesToRestAsOnTheBoard() {
        var motion = ArchiveBoxMotion()
        run(&motion, for: 10)
        #expect(!motion.isAtRest)
        run(&motion, for: 8.5)
        #expect(motion.isAtRest)
        for item in ArchiveBoxArt.Item.all {
            let pose = motion.pose(of: item)
            #expect(pose == ArchiveBoxMotion.still.pose(of: item))
            #expect(pose == item.rest)
        }
    }

    @Test func leavingTheBoxSettlesThePrintsAndComingBackLiftsThem() {
        var motion = ArchiveBoxMotion()
        run(&motion, for: 5)
        motion.hover(true)
        run(&motion, for: 1)
        #expect(motion.isLifted)
        motion.hover(false)
        #expect(!motion.isAtRest)
        run(&motion, for: 3)
        #expect(motion.isAtRest)
        // Home positions from hover.js.
        for (id, home) in [(5, [18.187, 50.5, 1.5, 0, 0, 0, 0]), (6, [56.292, 70.5, -2, 0, 0, 0, 0]), (7, [-19.919, 24.5, 2.5, 0, 0, 0, 0])] {
            expectClose(pose(id, motion), home, "home of \(id)")
            #expect(motion.pose(of: ArchiveBoxArt.Item.all[id])?.isInside == true)
        }
        motion.hover(true)
        #expect(!motion.isAtRest)
        run(&motion, for: 3)
        #expect(motion.pose(of: ArchiveBoxArt.Item.all[7])?.isInside == false)
        #expect(!motion.isAtRest, "prints float while the pointer stays")
    }

    @Test func turningRoundPartWayNeverJumps() {
        var motion = ArchiveBoxMotion()
        run(&motion, for: 5)
        var last = motion.pose(of: ArchiveBoxArt.Item.all[7])!
        for frame in 0..<400 {
            if frame % 23 == 0 { motion.hover(!motion.isHovered) }
            motion.advance(by: 1 / 60)
            let now = motion.pose(of: ArchiveBoxArt.Item.all[7])!
            #expect(hypot(now.x - last.x, now.y - last.y) < 20)
            last = now
        }
    }

    @Test func aPointerPassingDuringTheFallChangesNothing() {
        var motion = ArchiveBoxMotion()
        run(&motion, for: 1)
        motion.hover(true)
        run(&motion, for: 1)
        motion.hover(false)
        run(&motion, for: 3)
        #expect(motion.isLifted)
    }
}

@MainActor
struct ArchiveBoxViewTests {
    /// A window that says whether it can be seen, as macOS would.
    private final class SeenWindow: NSWindow {
        var isSeen = true {
            didSet { NotificationCenter.default.post(name: NSWindow.didChangeOcclusionStateNotification, object: self) }
        }
        override var occlusionState: NSWindow.OcclusionState { isSeen ? .visible : [] }
    }

    @Test func itRunsOnlyWhileItCanBeSeenAndHasSomethingToMove() {
        let view = ArchiveBoxView()
        #expect(!view.isRunning)
        let window = SeenWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 560), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = view
        #expect(view.isRunning)
        window.isSeen = false
        #expect(!view.isRunning)
        window.isSeen = true
        #expect(view.isRunning)

        var time = 0.0
        while view.isRunning, time < 30 {
            view.nextFrame(at: time)
            time += 1 / 60
        }
        #expect((15..<18).contains(time), "comes to rest on its own")
        view.hover(true)
        #expect(view.isRunning)
        view.show(scale: 1, headroom: 0, isStill: true)
        #expect(!view.isRunning)
        view.show(scale: 1, headroom: 0, isStill: false)
        view.hover(true)
        #expect(view.isRunning)
        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: window)
        #expect(!view.motion.isHovered)
        window.contentView = nil
        #expect(!view.isRunning)
    }

    /// Drawn for real, since a sheet's outline depends on how it is turned and curled.
    @Test(arguments: [0.0, 108, 400, 900])
    func everythingStartsOutOfSight(headroom: Double) throws {
        func picture(_ pose: @escaping (ArchiveBoxArt.Item) -> SheetPose?) throws -> Data? {
            let size = CGSize(width: 455, height: 447 + headroom)
            let context = try #require(CGContext(
                data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.translateBy(x: size.width / 2, y: size.height - headroom)
            context.scaleBy(x: 1, y: -1)
            context.translateBy(x: -ArchiveBoxArt.frame.midX, y: -ArchiveBoxArt.frame.minY)
            ArchiveBoxArt(context: context).draw(pose: pose)
            return context.makeImage()?.dataProvider?.data as Data?
        }
        let box = try picture { _ in nil }
        for item in ArchiveBoxArt.Item.all {
            var motion = ArchiveBoxMotion()
            motion.advance(by: item.fall.start + 0.0001)
            #expect(motion.pose(of: item, headroom: headroom) != nil)
            #expect(try picture { $0.id == item.id ? motion.pose(of: $0, headroom: headroom) : nil } == box, "item \(item.id)")
        }
    }

    @Test func reduceMotionShowsTheFinishedPictureAndIgnoresThePointer() {
        let view = ArchiveBoxView()
        view.show(scale: 1, headroom: 100, isStill: true)
        #expect(view.motion.isAtRest)
        view.hover(true)
        #expect(view.motion.isAtRest)
        #expect(!view.motion.isHovered)
        #expect(view.motion.pose(of: ArchiveBoxArt.Item.all[7]) == ArchiveBoxArt.Item.all[7].rest)
    }

    @Test func itLetsClicksAndDropsThrough() {
        let view = ArchiveBoxView()
        view.frame = NSRect(x: 0, y: 0, width: 460, height: 560)
        #expect(view.hitTest(NSPoint(x: 200, y: 200)) == nil)
    }
}

@MainActor
struct FirstSaveLayoutTests {
    private func used(_ layout: FirstSaveLayout) -> CGFloat {
        layout.art.height + layout.titleStyle.leading + SomewhereControlSize.regular.height + layout.gap * 2
    }

    @Test func fullSizeMatchesTheBoard() {
        // The sheet below the toolbar, as drawn.
        let layout = FirstSaveLayout(size: CGSize(width: 1184, height: 828))
        #expect(layout.scale == 1)
        #expect(layout.gap == SomewhereSpacing.s6)
        #expect(layout.titleStyle == .display)
    }

    @Test(arguments: [CGSize(width: 420, height: 336), CGSize(width: 420, height: 900), CGSize(width: 1400, height: 336), CGSize(width: 700, height: 560)])
    func everythingFits(size: CGSize) {
        let layout = FirstSaveLayout(size: size)
        #expect(layout.scale > 0.3)
        #expect(used(layout) + SomewhereSpacing.s4 * 2 <= size.height + 0.01)
        let style = layout.titleStyle
        let title = NSAttributedString(string: FirstSaveLayout.title, attributes: [.font: style.nsFont, .kern: style.trackingPoints])
        #expect(title.size().width <= size.width - LibraryMetrics.contentPadding * 2 + 1)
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
        #expect(SomewhereShortcut.screenshot.defaultShortcut.description == "⌥⌘4")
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
