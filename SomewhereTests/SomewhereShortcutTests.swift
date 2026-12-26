import AppKit
import KeyboardShortcuts
import Testing
@testable import Somewhere

struct SomewhereShortcutTests {
    @Test func coversEveryCaptureShortcutFromTheSpec() {
        #expect(Set(SomewhereShortcut.allCases) == [.saveAnything, .capturePanel, .screenshot, .savePage, .saveQuote])
    }

    @Test func storageNamesAreUniqueAndValid() {
        let names = SomewhereShortcut.allCases.map(\.name.rawValue)
        #expect(Set(names).count == names.count)
        for name in names {
            #expect(!name.isEmpty)
            #expect(!name.contains("."), "KeyboardShortcuts names can't contain a dot")
        }
    }

    @Test func namesCarryTheirDefaults() {
        for shortcut in SomewhereShortcut.allCases {
            #expect(shortcut.name.initialShortcut == shortcut.defaultShortcut)
        }
    }

    @Test func defaultShortcutsAreUnique() {
        let defaults = SomewhereShortcut.allCases.compactMap(\.defaultShortcut)
        #expect(Set(defaults).count == defaults.count)
    }

    /// Two to learn. The others are there for anyone who wants them.
    @Test func onlySavingAndScreenshotsHaveKeys() {
        #expect(SomewhereShortcut.allCases.filter { $0.defaultShortcut != nil } == [.saveAnything, .screenshot])
        #expect(SomewhereShortcut.saveAnything.defaultShortcut == .init(.s, modifiers: [.option, .command]))
        #expect(SomewhereShortcut.screenshot.defaultShortcut == .init(.four, modifiers: [.option, .command]))
    }

    @MainActor
    @Test(arguments: SomewhereShortcut.allCases)
    func defaultIsNotTakenBySystem(shortcut: SomewhereShortcut) {
        #expect(shortcut.defaultShortcut?.isTakenBySystem != true)
    }

    @Test func titlesAreUniqueAndFollowTheDesignRules() {
        let titles = SomewhereShortcut.allCases.map(\.setting.title)
        #expect(Set(titles).count == titles.count)
        for title in titles {
            #expect(!title.hasSuffix("."))
            #expect(title.first?.isUppercase == true)
        }
    }

    @Test func eachShortcutTriggersItsOwnAction() {
        let actions = SomewhereShortcut.allCases.map(\.action)
        #expect(Set(actions).count == actions.count)
        #expect(SomewhereShortcut.saveAnything.action == .saveAnything)
        #expect(SomewhereShortcut.capturePanel.action == .showCapturePanel)
        #expect(SomewhereShortcut.screenshot.action == .takeScreenshot)
        #expect(SomewhereShortcut.savePage.action == .savePage)
        #expect(SomewhereShortcut.saveQuote.action == .saveQuote)
    }
}

@MainActor
struct AppActionsTests {
    @Test func performRunsTheHandlerForThatActionOnly() {
        let actions = AppActions()
        var performed: [AppAction] = []
        actions.setHandler(for: .takeScreenshot) { performed.append(.takeScreenshot) }
        actions.setHandler(for: .openLibrary) { performed.append(.openLibrary) }

        actions.perform(.takeScreenshot)

        #expect(performed == [.takeScreenshot])
    }

    @Test func performWithoutAHandlerDoesNothing() {
        let actions = AppActions()
        #expect(!actions.hasHandler(for: .showCapturePanel))
        actions.perform(.showCapturePanel)
    }

    @Test func settingAHandlerReplacesTheOldOne() {
        let actions = AppActions()
        var calls: [String] = []
        actions.setHandler(for: .openSettings) { calls.append("old") }
        actions.setHandler(for: .openSettings) { calls.append("new") }

        actions.perform(.openSettings)

        #expect(calls == ["new"])
    }
}

/// Macs that ran Somewhere before have the first default, ⌃⌥⌘S, stored as if it had been chosen.
struct ScreenshotDefaultMoveTests {
    private let defaults = UserDefaults(suiteName: "SomewhereTests-\(UUID().uuidString)")!
    private let key = SomewhereShortcut.screenshot.storageKey
    private let old = KeyboardShortcuts.Shortcut(.s, modifiers: [.control, .option, .command])
    private let new = KeyboardShortcuts.Shortcut(.four, modifiers: [.option, .command])

    private func store(_ shortcut: KeyboardShortcuts.Shortcut, for action: SomewhereShortcut = .screenshot) throws {
        defaults.set(String(decoding: try JSONEncoder().encode(shortcut), as: UTF8.self), forKey: action.storageKey)
    }

    private var stored: KeyboardShortcuts.Shortcut? {
        defaults.string(forKey: key).flatMap { try? JSONDecoder().decode(KeyboardShortcuts.Shortcut.self, from: Data($0.utf8)) }
    }

    /// The move reads KeyboardShortcuts' own storage, so it has to agree with it on where and how.
    @MainActor @Test func readsWhatKeyboardShortcutsWrites() throws {
        let saved = UserDefaults.standard.object(forKey: key)
        defer { UserDefaults.standard.set(saved, forKey: key) }
        _ = SomewhereShortcut.screenshot.name
        UserDefaults.standard.set(String(decoding: try JSONEncoder().encode(old), as: UTF8.self), forKey: key)
        #expect(KeyboardShortcuts.getShortcut(for: .screenshot) == old)
    }

    @Test func theOldDefaultMoves() throws {
        try store(old)
        SomewhereShortcut.moveScreenshotDefault(in: defaults)
        #expect(stored == new)
    }

    @Test func aNewMacIsLeftToTheNewDefault() {
        SomewhereShortcut.moveScreenshotDefault(in: defaults)
        #expect(defaults.object(forKey: key) == nil)
    }

    @Test func aChosenShortcutIsKept() throws {
        let chosen = KeyboardShortcuts.Shortcut(.x, modifiers: [.control, .command])
        try store(chosen)
        SomewhereShortcut.moveScreenshotDefault(in: defaults)
        #expect(stored == chosen)
    }

    @Test func aClearedShortcutStaysCleared() {
        defaults.set(false, forKey: key)
        SomewhereShortcut.moveScreenshotDefault(in: defaults)
        #expect(defaults.object(forKey: key) as? Bool == false)
    }

    @Test func choosingTheOldDefaultAfterTheMoveIsKept() throws {
        try store(old)
        SomewhereShortcut.moveScreenshotDefault(in: defaults)
        try store(old)
        SomewhereShortcut.moveScreenshotDefault(in: defaults)
        #expect(stored == old)
    }

    @Test func choosingTheOldDefaultOnANewMacIsKept() throws {
        SomewhereShortcut.moveScreenshotDefault(in: defaults)
        try store(old)
        SomewhereShortcut.moveScreenshotDefault(in: defaults)
        #expect(stored == old)
    }

    @Test func staysPutWhenAnotherActionHasTheNewOne() throws {
        try store(old)
        try store(new, for: .savePage)
        SomewhereShortcut.moveScreenshotDefault(in: defaults)
        #expect(stored == old)
    }
}

/// Macs that ran Somewhere before have ⌃⌥⌘K, L and T stored as if they had been chosen.
struct OldDefaultsTests {
    private let defaults = UserDefaults(suiteName: "SomewhereTests-\(UUID().uuidString)")!
    private let modifiers: NSEvent.ModifierFlags = [.control, .option, .command]

    private func store(_ shortcut: KeyboardShortcuts.Shortcut, for action: SomewhereShortcut) throws {
        defaults.set(String(decoding: try JSONEncoder().encode(shortcut), as: UTF8.self), forKey: action.storageKey)
    }

    private func isCleared(_ action: SomewhereShortcut) -> Bool { defaults.object(forKey: action.storageKey) as? Bool == false }
    private func isUntouched(_ action: SomewhereShortcut) -> Bool { defaults.object(forKey: action.storageKey) == nil }

    @Test func theOldKeysGoAndTheNewOneIsFree() throws {
        try store(.init(.k, modifiers: modifiers), for: .capturePanel)
        try store(.init(.l, modifiers: modifiers), for: .savePage)
        try store(.init(.t, modifiers: modifiers), for: .saveQuote)
        try store(.init(.four, modifiers: [.option, .command]), for: .screenshot)
        SomewhereShortcut.moveDefaults(in: defaults)
        #expect(isCleared(.capturePanel) && isCleared(.savePage) && isCleared(.saveQuote))
        #expect(defaults.string(forKey: SomewhereShortcut.screenshot.storageKey) != nil)
        #expect(isUntouched(.saveAnything), "it gets its default when it is first read")
    }

    @Test func chosenKeysStay() throws {
        try store(.init(.f5), for: .capturePanel)
        // The page's old keys, but on another action.
        try store(.init(.l, modifiers: modifiers), for: .saveQuote)
        SomewhereShortcut.moveDefaults(in: defaults)
        #expect(defaults.string(forKey: SomewhereShortcut.capturePanel.storageKey) != nil)
        #expect(defaults.string(forKey: SomewhereShortcut.saveQuote.storageKey) != nil)
    }

    @Test func theOldKeysCanBeChosenAgain() throws {
        SomewhereShortcut.moveDefaults(in: defaults)
        try store(.init(.k, modifiers: modifiers), for: .capturePanel)
        SomewhereShortcut.moveDefaults(in: defaults)
        #expect(!isCleared(.capturePanel))
    }

    /// Both would run.
    @Test func theNewKeysAreLeftToWhateverHasThem() throws {
        try store(.init(.s, modifiers: [.option, .command]), for: .savePage)
        SomewhereShortcut.moveDefaults(in: defaults)
        #expect(isCleared(.saveAnything))
        #expect(!isCleared(.savePage))
    }

    @Test func aNewMacIsLeftToTheDefaults() {
        SomewhereShortcut.moveDefaults(in: defaults)
        #expect(SomewhereShortcut.allCases.allSatisfy(isUntouched))
    }
}

@MainActor
struct SaveAnythingTests {
    @Test func selectedTextComesFirst() {
        #expect(SaveAnything.step(selection: .text("Ink"), isBrowser: true) == .saveQuote("Ink"))
        #expect(SaveAnything.step(selection: .text("Ink"), isBrowser: false) == .saveQuote("Ink"))
    }

    /// What the address bar has selected once it is clicked.
    @Test(arguments: ["https://example.com/brush?a=1", "example.com", "example.com/brush"])
    func anAddressSelectedInABrowserMeansThePage(address: String) {
        #expect(SaveAnything.step(selection: .text(address), isBrowser: true) == .savePage)
        #expect(SaveAnything.step(selection: .text(address), isBrowser: false) == .saveQuote(address))
    }

    @Test(arguments: ["Ink", "Ink.", "See example.com", "me@example.com"])
    func otherWordsInABrowserAreAQuote(words: String) {
        #expect(SaveAnything.step(selection: .text(words), isBrowser: true) == .saveQuote(words))
    }

    @Test func aSelectionThatCannotBeReadIsNotMistakenForThePage() {
        #expect(SaveAnything.step(selection: .unreadable, isBrowser: true) == .sayQuoteFailed)
        #expect(SaveAnything.step(selection: .unreadable, isBrowser: false) == .openPanel)
    }

    @Test(arguments: [Selection.nothing, .text(" \n")])
    func withoutTextItIsThePageOrThePanel(selection: Selection) {
        #expect(SaveAnything.step(selection: selection, isBrowser: true) == .savePage)
        #expect(SaveAnything.step(selection: selection, isBrowser: false) == .openPanel)
    }
}
