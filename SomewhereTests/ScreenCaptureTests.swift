import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import Somewhere

struct CaptureGeometryTests {
    // A Retina laptop as the primary display, a 1x display to its right standing taller,
    // and a Retina display above the laptop. AppKit coordinates: y goes up from the
    // primary display's bottom-left.
    let laptop = CaptureDisplay(id: 1, frame: CGRect(x: 0, y: 0, width: 1512, height: 982), scale: 2)
    let external = CaptureDisplay(id: 2, frame: CGRect(x: 1512, y: -200, width: 1920, height: 1200), scale: 1)
    let above = CaptureDisplay(id: 3, frame: CGRect(x: 0, y: 982, width: 2560, height: 1440), scale: 2)
    let left = CaptureDisplay(id: 4, frame: CGRect(x: -1440, y: 0, width: 1440, height: 900), scale: 2)

    @Test func selectionWorksInEveryDragDirection() {
        let bounds = laptop.frame
        let expected = CGRect(x: 100, y: 200, width: 300, height: 400)
        #expect(CaptureGeometry.selection(from: CGPoint(x: 100, y: 200), to: CGPoint(x: 400, y: 600), clampedTo: bounds) == expected)
        #expect(CaptureGeometry.selection(from: CGPoint(x: 400, y: 600), to: CGPoint(x: 100, y: 200), clampedTo: bounds) == expected)
        #expect(CaptureGeometry.selection(from: CGPoint(x: 100, y: 600), to: CGPoint(x: 400, y: 200), clampedTo: bounds) == expected)
    }

    @Test func selectionStaysOnTheDisplayItStartedOn() {
        // Dragging off the laptop onto the external display stops at the laptop's edge.
        let rect = CaptureGeometry.selection(from: CGPoint(x: 1400, y: 500), to: CGPoint(x: 1800, y: -150), clampedTo: laptop.frame)
        #expect(rect == CGRect(x: 1400, y: 0, width: 112, height: 500))
    }

    @Test func mapsToTopLeftCoordinatesOnThePrimaryDisplay() throws {
        let region = try #require(CaptureGeometry.region(for: CGRect(x: 100, y: 682, width: 200, height: 100), on: laptop))
        #expect(region.displayRect == CGRect(x: 100, y: 200, width: 200, height: 100))
        #expect(region.pixelSize == (400, 200))
    }

    @Test func mapsToTopLeftCoordinatesOnAnOffsetDisplay() throws {
        // The external display's top edge is at y = 1000, its left at x = 1512.
        let region = try #require(CaptureGeometry.region(for: CGRect(x: 1612, y: 800, width: 300, height: 150), on: external))
        #expect(region.displayRect == CGRect(x: 100, y: 50, width: 300, height: 150))
        #expect(region.pixelSize == (300, 150))
    }

    @Test func mapsToTopLeftCoordinatesOnDisplaysAboveAndLeft() throws {
        let top = try #require(CaptureGeometry.region(for: CGRect(x: 0, y: 2322, width: 100, height: 100), on: above))
        #expect(top.displayRect == CGRect(x: 0, y: 0, width: 100, height: 100))

        let side = try #require(CaptureGeometry.region(for: CGRect(x: -1440, y: 0, width: 1440, height: 900), on: left))
        #expect(side.displayRect == CGRect(x: 0, y: 0, width: 1440, height: 900))
        #expect(side.pixelSize == (2880, 1800))
    }

    @Test func snapsOutwardsToWholePixels() throws {
        let region = try #require(CaptureGeometry.region(for: CGRect(x: 10.3, y: 10.3, width: 20.1, height: 20.1), on: laptop))
        #expect(region.globalRect == CGRect(x: 10, y: 10, width: 20.5, height: 20.5))
        #expect(region.pixelSize == (41, 41))

        let oneX = try #require(CaptureGeometry.region(for: CGRect(x: 1600.4, y: 0.6, width: 10.2, height: 10.2), on: external))
        #expect(oneX.globalRect == CGRect(x: 1600, y: 0, width: 11, height: 11))
    }

    @Test func tinySelectionsCancel() {
        #expect(CaptureGeometry.region(for: CGRect(x: 10, y: 10, width: 0, height: 0), on: laptop) == nil)
        #expect(CaptureGeometry.region(for: CGRect(x: 10, y: 10, width: 300, height: 2), on: laptop) == nil)
    }
}

struct ScreenshotItemTests {
    let now = Date(timeIntervalSince1970: 1_765_000_000)

    @Test func buildsAScreenshotInTheInboxWithItsSourceApp() {
        let item = Screenshot.makeItem(
            source: FrontmostApp(name: "Figma", bundleID: "com.figma.Desktop"),
            ownBundleID: "com.rcurio.Nen",
            now: now
        )
        #expect(item.type == .screenshot)
        #expect(item.inInbox)
        #expect(item.spaceIDs.isEmpty)
        #expect(item.source == ItemSource(appName: "Figma", bundleID: "com.figma.Desktop"))
        #expect(item.source.url == nil)
        #expect(item.createdAt == now)
    }

    @Test func somewhereIsNeverTheSource() {
        let item = Screenshot.makeItem(source: FrontmostApp(name: "Somewhere", bundleID: "com.rcurio.Nen"), ownBundleID: "com.rcurio.Nen")
        #expect(item.source == ItemSource())
    }

    @Test func noFrontmostAppMeansNoSource() {
        #expect(Screenshot.makeItem(source: nil, ownBundleID: "com.rcurio.Nen").source == ItemSource())
    }

    @Test func savesThroughTheStoreAsAPNGWithThumbnail() async throws {
        let folder = try TemporaryFolder()
        let store = LibraryStore(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory))
        let png = folder.url.appending(path: "capture.png")
        try Screenshot.writePNG(try Fixtures.makeCGImage(width: 400, height: 200), scale: 2, to: png)

        let item = Screenshot.makeItem(source: FrontmostApp(name: "Safari", bundleID: "com.apple.Safari"), ownBundleID: "com.rcurio.Nen")
        let saved = try await store.create(item, original: png)

        #expect(saved.originalFilename == "original.png")
        #expect(try store.allItems().map(\.id) == [item.id])
        #expect(try store.item(id: item.id).type == .screenshot)
        #expect(FileManager.default.fileExists(atPath: store.thumbnailURL(for: item.id).path))
    }

    @Test func pngRecordsTheDisplayScale() throws {
        let folder = try TemporaryFolder()
        let png = folder.url.appending(path: "capture.png")
        try Screenshot.writePNG(try Fixtures.makeCGImage(width: 40, height: 20), scale: 2, to: png)

        let source = try #require(CGImageSourceCreateWithURL(png as CFURL, nil))
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        #expect((properties[kCGImagePropertyDPIWidth] as? Double) == 144)
        #expect((properties[kCGImagePropertyPixelWidth] as? Int) == 40)
    }
}

struct ScreenRecordingStepTests {
    @Test func capturesWhenAllowed() {
        #expect(ScreenRecordingStep.next(hasAccess: true, hasAskedBefore: false) == .capture)
        #expect(ScreenRecordingStep.next(hasAccess: true, hasAskedBefore: true) == .capture)
    }

    @Test func asksMacOSTheFirstTime() {
        #expect(ScreenRecordingStep.next(hasAccess: false, hasAskedBefore: false) == .askSystem)
    }

    @Test func explainsTheFixAfterThat() {
        #expect(ScreenRecordingStep.next(hasAccess: false, hasAskedBefore: true) == .explainFix)
    }
}
