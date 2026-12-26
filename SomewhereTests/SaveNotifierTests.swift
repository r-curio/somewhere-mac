import CoreGraphics
import Foundation
import Testing
import UserNotifications
@testable import Somewhere

struct SaveNotifierTests {
    @Test func savedToTheInbox() {
        #expect(SaveNote.saved(.inbox).title == "Saved to Unsorted")
    }

    @Test func savedToASpaceNamesIt() {
        #expect(SaveNote.saved(.space("Brand refresh")).title == "Saved to Brand refresh")
    }

    @Test func problemsUseTheirMessage() {
        #expect(SaveNote.problem("Somewhere can’t save “Report.pdf”").title == "Somewhere can’t save “Report.pdf”")
    }

    @Test func aPageSavedBeforeSaysSo() {
        #expect(SaveNote.alreadySaved.title == "Already in Somewhere")
    }

    /// A click on it goes to the switch it names. A click on any other opens the library.
    @Test @MainActor func automationOffNamesTheFixAndLeadsToIt() throws {
        let note = SaveNote.automationOff(browser: "Safari")
        #expect(note.title == "Turn on Safari in Automation to save its pages")
        let request = SaveNotifier.request(for: note, attachmentURL: nil)
        let address = try #require(request.content.userInfo[SaveNotifier.settingsURLKey] as? String)
        #expect(address.hasSuffix("?Privacy_Automation"))
        for other in [SaveNote.saved(.inbox), .alreadySaved, .problem("No page to save")] {
            #expect(SaveNotifier.request(for: other, attachmentURL: nil).content.userInfo.isEmpty)
        }
    }

    @Test @MainActor func requestHasOnlyATitleAndIsGrouped() {
        let request = SaveNotifier.request(for: .saved(.inbox), attachmentURL: nil)
        #expect(request.content.title == "Saved to Unsorted")
        #expect(request.content.subtitle.isEmpty)
        #expect(request.content.body.isEmpty)
        #expect(request.content.threadIdentifier == SaveNotifier.threadIdentifier)
        #expect(request.content.attachments.isEmpty)
        #expect(request.trigger == nil)
    }

    @Test @MainActor func requestAttachesTheThumbnail() throws {
        let folder = try TemporaryFolder()
        let url = folder.url.appending(path: "thumbnail.png")
        try Fixtures.writeImage(width: 40, height: 20, to: url)

        let request = SaveNotifier.request(for: .saved(.inbox), attachmentURL: url)
        #expect(request.content.attachments.count == 1)
    }
}

@MainActor
struct SaveNotifierSettingTests {
    private let defaults = UserDefaults(suiteName: "SomewhereTests-\(UUID().uuidString)")!

    @Test func confirmationsAreOnUntilTurnedOff() {
        #expect(SaveNotifier.shouldPost(.saved(.inbox), defaults: defaults))
        defaults.set(false, forKey: SaveNotifier.settingKey)
        #expect(!SaveNotifier.shouldPost(.saved(.inbox), defaults: defaults))
        #expect(!SaveNotifier.shouldPost(.alreadySaved, defaults: defaults))
        defaults.set(true, forKey: SaveNotifier.settingKey)
        #expect(SaveNotifier.shouldPost(.saved(.inbox), defaults: defaults))
    }

    /// A save that failed has to be said, whatever the switch.
    @Test func problemsAreAlwaysShown() {
        defaults.set(false, forKey: SaveNotifier.settingKey)
        #expect(SaveNotifier.shouldPost(.problem("Couldn’t save that"), defaults: defaults))
        #expect(SaveNotifier.shouldPost(.automationOff(browser: "Safari"), defaults: defaults))
    }
}

struct SaveNotifierTestGuardTests {
    /// Tests run inside the real app; posting from them would spend Somewhere's one-time
    /// notification permission prompt.
    @Test func neverPostsDuringTests() {
        #expect(SaveNotifier.isRunningTests)
    }
}
