import AppKit
import Foundation
import Testing
@testable import Somewhere

struct SomewhereIconTests {
    @Test func somewhereBrandAssets() throws {
        #expect(Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String == "Somewhere")
        #expect(Bundle.main.executableURL?.lastPathComponent == "Somewhere")
        #expect(Bundle.main.bundleIdentifier == "com.rcurio.Nen")
        let icon = try #require(NSImage(named: "MenuBarIcon"))
        #expect(icon.isTemplate)
        #expect(icon.size == NSSize(width: 18, height: 18))
        #expect(NSImage(named: "Wisp") != nil)
    }

    @Test(arguments: SomewhereIconName.allCases) func everyIconIsInTheApp(_ name: SomewhereIconName) throws {
        let image = try #require(NSImage(named: name.rawValue))
        #expect(image.size == NSSize(width: 24, height: 24))
        #expect(image.isTemplate)
    }

    @Test func sidebarsUseOrigami() {
        for page in SettingsPage.allCases { #expect(page.icon.isOrigami) }
        #expect(SpaceIcon.standard.isOrigami)
    }

    @Test func theLicenceIsInTheApp() throws {
        let url = try #require(Bundle.main.url(forResource: "MingCute", withExtension: "txt"))
        #expect(try String(contentsOf: url, encoding: .utf8).contains("Apache License"))
    }

    /// Every icon comes from Origami or MingCute, so nothing falls back to SF Symbols.
    @Test func noSFSymbols() throws {
        let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Somewhere")
        let files = try #require(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil))
        for case let file as URL in files where file.pathExtension == "swift" {
            let source = try String(contentsOf: file, encoding: .utf8)
            #expect(!source.contains("systemName:") && !source.contains("systemImage:") && !source.contains("systemSymbolName"), "\(file.lastPathComponent)")
        }
    }
}

@MainActor
struct WispSaveTests {
    @Test func gesturesStartAndEndAtRestAndStayInsideTheButton() {
        let motion = WispPose.save
        #expect(motion.value(time: 0) == WispPose())
        // Cubic interpolation can leave a fraction of a unit at the last sample.
        let end = motion.value(time: motion.duration)
        #expect(abs(end.drop) < 1e-10 && abs(end.tilt) < 1e-10)
        #expect(abs(end.height - 1) < 1e-10 && abs(end.eyesOpen - 1) < 1e-10)
        let bounds = CGRect(x: 0, y: 0, width: 18, height: 18)
        var blinks = false, hops = false
        for time in stride(from: 0.0, through: motion.duration, by: 1.0 / 120) {
            let pose = motion.value(time: time)
            let frame = pose.silhouette(side: bounds.width).cgPath.boundingBoxOfPath
            #expect(!frame.isEmpty && bounds.contains(frame))
            if pose.eyesOpen < 0.2 { blinks = true }
            if pose.drop < 0 && pose.tilt < 0 { hops = true }
        }
        #expect(blinks && hops)
    }

    @Test func saveKeepsTheTemplateAndReturnsToTheOriginalButtonImage() async throws {
        let controller = StatusItemController()
        controller.install()
        defer { controller.uninstall() }
        let button = try #require(controller.button)
        let still = try #require(button.image)
        controller.celebrateSave()
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            await Task.yield()
            #expect(controller.savePose == nil)
        } else {
            for _ in 0..<30 where controller.savePose == nil {
                try await Task.sleep(for: .milliseconds(10))
            }
            let moving = try #require(button.image)
            #expect(moving !== still)
            #expect(moving.isTemplate && moving.size == still.size)
            #expect(moving.accessibilityDescription == still.accessibilityDescription)
            controller.celebrateSave()
            for _ in 0..<100 where controller.savePose != nil {
                try await Task.sleep(for: .milliseconds(20))
            }
        }
        #expect(button.image === still)
        #expect(controller.savePose == nil)
    }
}
