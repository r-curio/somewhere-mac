import AppKit
import KeyboardShortcuts
import ServiceManagement
import Testing
@testable import Somewhere

struct SettingTests {
    @Test func idsAreUniqueAndEverySettingIsOnItsPage() {
        #expect(Set(Setting.all.map(\.id)).count == Setting.all.count)
        for page in SettingsPage.allCases { #expect(Setting.all.contains { $0.page == page }) }
        for (settings, page) in [
            (Setting.general, SettingsPage.general), (Setting.appearance, .appearance), (Setting.sync, .sync), (Setting.ai, .ai), (Setting.about, .about),
        ] { #expect(settings.allSatisfy { $0.page == page }) }
    }

    @Test func textFollowsTheDesignRules() {
        for text in Setting.all.flatMap({ [$0.title, $0.summary] }) {
            #expect(!text.hasSuffix("."))
            #expect(text.first?.isUppercase == true || text.hasPrefix("i"))
            #expect(!text.contains { "·•|/—".contains($0) })
        }
    }

    @Test func plannedSettingsAreUnavailable() {
        for setting in [Setting.importSaves, .dailyView, .playVideosOnHover, .cardSize, .titlesOnCards, .font, .largestVideo, .appLanguage] { #expect(!setting.isAvailable) }
        for setting in [Setting.onThisMac, .withMyOwnKey, .writeTitles, .suggestSpace, .similarSaves, .searchByMeaning, .textInScreenshots] {
            #expect(!setting.isAvailable)
        }
        for setting in [Setting.openAtLogin, .notifyWhenSaved, .theme, .takeScreenshot, .mcpServer] { #expect(setting.isAvailable) }
    }

    /// Nothing may look as if it syncs until it does (#5).
    @Test func onlyTheLibraryLocationWorksOnSync() {
        #expect(Setting.sync.filter(\.isAvailable) == [.libraryLocation])
    }

    @Test(arguments: [
        ("login", ["openAtLogin"]), ("LOGIN open", ["openAtLogin"]), ("shot", ["takeScreenshot", "textInScreenshots"]),
        ("mcp", ["mcpServer"]), ("save quote", ["saveQuote"]), ("setup", ["mcpServer", "setupPrompt", "setupText"]),
        ("prompt", ["setupPrompt"]), ("nothing like this", []), ("  ", []),
    ])
    func searchFindsByName(query: String, ids: [String]) {
        #expect(Setting.matching(query).map(\.id) == ids)
    }

    /// "AI" is inside "daily", and nobody means that.
    @Test func shortWordsStartAWord() {
        let found = Setting.matching("ai")
        #expect(!found.contains(.dailyView))
        #expect(found.contains(.mcpServer))
    }
}

@MainActor
struct SettingsNavigationTests {
    let settings = SettingsNavigation()

    @Test func backAndForwardFollowThePages() {
        settings.open()
        #expect(settings.page == .general && !settings.canGoForward)
        settings.show(.sync)
        settings.show(.about)
        settings.goBack()
        #expect(settings.page == .sync && settings.canGoForward)
        settings.goForward()
        #expect(settings.page == .about)
        settings.goBack()
        settings.show(.ai)
        #expect(!settings.canGoForward)
        settings.goBack()
        settings.goBack()
        #expect(settings.page == .general && settings.isOpen)
        // Nothing before the first page but the library.
        settings.goBack()
        #expect(!settings.isOpen)
    }

    @Test func openingAgainKeepsThePage() {
        settings.open()
        settings.show(.ai)
        settings.open()
        #expect(settings.page == .ai)
        settings.close()
        settings.open()
        #expect(settings.page == .general)
    }

    @Test func aResultOpensItsPage() {
        settings.open()
        settings.query = "screen"
        #expect(settings.highlighted == "takeScreenshot")
        settings.moveHighlight(by: 1)
        settings.moveHighlight(by: 1)
        settings.openHighlighted()
        #expect(settings.page == .ai && !settings.isSearching && settings.revealed == "textInScreenshots")
    }

    @Test func escapeClearsTheSearchThenLeaves() {
        settings.open()
        settings.query = "theme"
        #expect(settings.handle(.escape, modifiers: []))
        #expect(settings.isOpen && !settings.isSearching)
        #expect(settings.handle(.escape, modifiers: []))
        #expect(!settings.isOpen)
    }

    @Test func aControlOnThePageGetsTheOtherKeys() {
        settings.open()
        var keys: [LibraryKey] = []
        settings.pageKeys = { keys.append($0); return $0 != .up }
        #expect(settings.handle(.right, modifiers: [.numericPad, .function]))
        #expect(settings.handle(.space, modifiers: []))
        #expect(!settings.handle(.up, modifiers: []))
        #expect(!settings.handle(.left, modifiers: .command))
        #expect(settings.handle(.escape, modifiers: []))
        #expect(keys == [.right, .space, .up] && !settings.isOpen)
    }

    /// The library is covered, so its keys must not sort, trash or open anything.
    @Test func libraryKeysDoNothingMeanwhile() {
        let item = Item(type: .note, text: "Waiting")
        let model = LibraryModel { _ in .empty }
        model.selection = [item.id]
        model.openItemID = item.id
        model.settings.open()
        for key in [LibraryKey.delete, .right, .enter, .character("a"), .character("1")] {
            #expect(!model.handle(key, modifiers: []))
        }
        #expect(model.pendingTrash.isEmpty)
        #expect(model.handle(.escape, modifiers: []))
        #expect(!model.settings.isOpen)
        #expect(model.selection == [item.id] && model.openItemID == item.id)
    }

    /// Somewhere's global shortcuts are off while one is being recorded, and must come back.
    @Test func leavingStopsRecording() {
        settings.open()
        settings.recorder.start(.screenshot, in: nil)
        #expect(!KeyboardShortcuts.isEnabled)
        #expect(!settings.handle(.escape, modifiers: []))
        settings.close()
        #expect(KeyboardShortcuts.isEnabled && !settings.recorder.isRecording)
    }
}

@MainActor
struct ShortcutRecorderTests {
    private func press(_ characters: String, _ code: UInt16, _ modifiers: NSEvent.ModifierFlags = []) throws -> ShortcutRecorder.Answer {
        ShortcutRecorder.answer(to: try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0, context: nil,
            characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code
        )))
    }

    @Test func keysWhileRecording() throws {
        #expect(try press("4", 21, [.option, .command]) == .record(.init(.four, modifiers: [.option, .command])))
        #expect(try press("4", 21) == .refuse)
        #expect(try press("4", 21, .shift) == .refuse)
        #expect(try press("\u{1B}", 53) == .cancel)
        #expect(try press("\u{7F}", 51) == .clear)
        #expect(try press("\t", 48) == .moveOn)
        #expect(try press("\u{F708}", 96, .function) == .record(.init(.f5)))
    }

    /// Recording ⌘V as a global shortcut would take Paste away from every app.
    @Test func findsMenuItemsWithTheSameKeys() {
        let edit = NSMenu()
        edit.addItem(withTitle: "Paste", action: nil, keyEquivalent: "v")
        edit.addItem(withTitle: "Redo", action: nil, keyEquivalent: "Z")
        let main = NSMenu()
        main.addItem(withTitle: "Edit", action: nil, keyEquivalent: "").submenu = edit
        #expect(ShortcutRecorder.menuItem(using: .init(.v, modifiers: .command), in: main)?.title == "Paste")
        #expect(ShortcutRecorder.menuItem(using: .init(.z, modifiers: [.command, .shift]), in: main)?.title == "Redo")
        #expect(ShortcutRecorder.menuItem(using: .init(.z, modifiers: .command), in: main) == nil)
        #expect(ShortcutRecorder.menuItem(using: .init(.v, modifiers: [.command, .option]), in: main) == nil)
        for key in [KeyboardShortcuts.Key.v, .c, .q] {
            #expect(ShortcutRecorder.menuItem(using: .init(key, modifiers: .command), in: NSApp.mainMenu) != nil)
        }
    }

    @Test func capsAreOneKeyEach() {
        #expect(KeyboardShortcuts.Shortcut(.four, modifiers: [.option, .command]).keys == ["⌥", "⌘", "4"])
        #expect(KeyboardShortcuts.Shortcut(.k, modifiers: [.control, .option, .command]).keys == ["⌃", "⌥", "⌘", "K"])
        #expect(KeyboardShortcuts.Shortcut(.f12, modifiers: [.shift]).keys == ["⇧", "F12"])
    }
}

/// All through a stand-in: the tests never touch this Mac's login items.
@MainActor
struct LoginItemTests {
    @Test func turnsOnAndOff() {
        let item = LoginItem(service: FakeLoginItem())
        #expect(!item.isOn)
        item.set(true)
        #expect(item.isOn && !item.needsApproval && !item.couldNotChange)
        item.set(false)
        #expect(!item.isOn)
    }

    @Test func waitsForApproval() {
        let item = LoginItem(service: FakeLoginItem("needsApproval"))
        item.set(true)
        #expect(item.isOn && item.needsApproval && !item.couldNotChange)
        item.set(false)
        #expect(!item.isOn && !item.needsApproval)
    }

    @Test func staysOffAndSaysSoWhenMacOSRefuses() {
        let item = LoginItem(service: FakeLoginItem("fails"))
        item.set(true)
        #expect(!item.isOn && item.couldNotChange)
    }

    /// It can be turned off in System Settings while Somewhere is open.
    @Test func followsChangesMadeElsewhere() {
        let service = FakeLoginItem()
        let item = LoginItem(service: service)
        item.set(true)
        try? service.unregister()
        item.refresh()
        #expect(!item.isOn)
    }
}

struct MCPSetupTests {
    @Test func thePromptNamesTheRunningApp() {
        #expect(FileManager.default.isExecutableFile(atPath: MCPSetting.command))
        #expect(MCPSetting.command == Bundle.main.executableURL?.resolvingSymlinksInPath().path)
        #expect(MCPSetting.prompt == """
            Connect Somewhere to this AI app. Somewhere keeps my saved images, links, quotes, notes and colours on this Mac, and has a read-only MCP server.

            1. Add an MCP server named "somewhere" to your own settings. Keep any servers already there. It runs locally over stdio.
               Command: \(MCPSetting.command)
               Argument: mcp
            2. Tell me if I need to restart this app.
            3. Once it is connected, use the Somewhere "find" tool and tell me how many saves I have.

            If you can't change your own settings, show me exactly what to paste and where.
            """)
    }

    @Test func theSetupTextIsJSONThatStartsTheRunningApp() throws {
        struct Configuration: Decodable {
            struct Server: Decodable, Equatable { var command: String, args: [String] }
            var mcpServers: [String: Server]
        }
        let read = try JSONDecoder().decode(Configuration.self, from: Data(MCPSetting.configuration.utf8))
        #expect(read.mcpServers == ["somewhere": .init(command: MCPSetting.command, args: ["mcp"])])
    }

    /// On a pasteboard of its own, so the tests leave the clipboard alone.
    @Test func copyingReplacesWhatWasThere() {
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        pasteboard.setString("Old", forType: .string)
        MCPSetting.copy(MCPSetting.prompt, to: pasteboard)
        #expect(pasteboard.string(forType: .string) == MCPSetting.prompt)
    }

    @Test func aSettingCanWaitForAnother() {
        for setting in [Setting.setupPrompt, .setupText] {
            #expect(setting.available(true) == setting)
            #expect(!setting.available(false).isAvailable)
            #expect(setting.available(false).id == setting.id)
        }
    }
}

@MainActor
struct SettingsMenuTests {
    /// ⌘, with no library window goes to the app's menu, where SwiftUI's own item would open an
    /// empty window.
    @Test func theAppMenuHasOneSettingsItemAndItIsOurs() throws {
        func items(_ menu: NSMenu) -> [NSMenuItem] { menu.items + menu.items.compactMap(\.submenu).flatMap(items) }
        let found = items(try #require(NSApp.mainMenu)).filter { $0.keyEquivalent == "," }
        #expect(found.count == 1)
        let item = try #require(found.first)

        var opened = 0
        AppActions.shared.setHandler(for: .openSettings) { opened += 1 }
        defer { LibraryWindowController.registerHandler() }
        let menu = try #require(item.menu)
        menu.performActionForItem(at: menu.index(of: item))
        #expect(opened == 1)
    }
}
