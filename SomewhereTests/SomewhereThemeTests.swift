import AppKit
import Foundation
import Testing
@testable import Somewhere

struct SomewhereThemeTests {
    @Test(arguments: [
        (.midnight, 0x12233C), (.denim, 0x3A5378), (.lagoon, 0x1B4350), (.graphite, 0x1E2127), (.blush, 0xF0C4CE),
    ] as [(SomewhereTheme, UInt32)])
    func windowColoursMatchPaper(theme: SomewhereTheme, hex: UInt32) {
        #expect(theme.window.value == hex)
    }

    @Test func everyThemeHasEveryToken() {
        let names = SomewhereTheme.midnight.tokens.map(\.name)
        #expect(Set(names).count == names.count)
        for theme in SomewhereTheme.allCases { #expect(theme.tokens.map(\.name) == names) }
    }

    /// WCAG AA: 4.5 for text, 3 for icons and marks. Rows are read plain, hovered and selected;
    /// a selected row shows no muted text.
    @Test(arguments: SomewhereTheme.allCases)
    func everythingOnTheWindowIsReadable(theme: SomewhereTheme) {
        let window = RGB(theme.window)
        for ground in [window, RGB(theme.wash, over: window), RGB(theme.selected, over: window)] {
            #expect(RGB(theme.onWindow).contrast(with: ground) >= 4.5)
            #expect(RGB(theme.onWindowIcon).contrast(with: ground) >= 3)
        }
        for ground in [window, RGB(theme.wash, over: window)] {
            #expect(RGB(theme.onWindowMuted).contrast(with: ground) >= 4.5)
        }
        #expect(RGB(SomewherePalette.onDark).contrast(with: RGB(theme.fill)) >= 4.5)
        for colour in SpaceColour.allCases {
            for ground in [window, RGB(theme.wash, over: window), RGB(theme.selected, over: window)] {
                #expect(RGB(theme.space(colour)).contrast(with: ground) >= 3, "\(colour)")
            }
        }
    }

    @Test func textOnTheSheetIsReadable() {
        for token in [SomewherePalette.text, SomewherePalette.textMuted, SomewherePalette.brand] {
            #expect(RGB(token).contrast(with: RGB(SomewherePalette.sheet)) >= 4.5, "\(token.name)")
        }
    }

    /// The window keeps its content and takes the new colour and appearance in place.
    @Test @MainActor func openWindowChangesTheme() {
        let window = NSWindow(contentRect: .init(x: 0, y: 0, width: 10, height: 10), styleMask: .titled, backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        for theme in SomewhereTheme.allCases {
            LibraryWindowController.dress(window, in: theme)
            #expect(window.backgroundColor == theme.window.nsColor)
            #expect(window.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == (theme == .blush ? .aqua : .darkAqua))
        }
    }

    @Test @MainActor func themeIsRememberedAndStartsAtMidnight() throws {
        let name = "SomewhereThemeTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = ThemeStore(defaults: defaults)
        #expect(store.theme == .midnight)
        store.theme = .blush
        #expect(ThemeStore(defaults: defaults).theme == .blush)
        // Picked before the themes were renamed.
        for (old, theme) in [("aizome", SomewhereTheme.lagoon), ("sumi", .graphite), ("sakura", .blush)] {
            defaults.set(old, forKey: ThemeStore.key)
            #expect(ThemeStore(defaults: defaults).theme == theme)
        }
        // A theme from a newer Somewhere falls back rather than failing.
        defaults.set("tangerine", forKey: ThemeStore.key)
        #expect(ThemeStore(defaults: defaults).theme == .midnight)
    }
}

/// A colour as macOS would show it, for measuring contrast.
struct RGB {
    var r, g, b: Double

    init(_ token: ColorToken, over ground: RGB? = nil) {
        func channel(_ shift: UInt32, _ under: Double) -> Double {
            Double((token.value >> shift) & 0xFF) / 255 * token.opacity + under * (1 - token.opacity)
        }
        r = channel(16, ground?.r ?? 0)
        g = channel(8, ground?.g ?? 0)
        b = channel(0, ground?.b ?? 0)
    }

    private var luminance: Double {
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }

    func contrast(with other: RGB) -> Double {
        let (high, low) = (max(luminance, other.luminance), min(luminance, other.luminance))
        return (high + 0.05) / (low + 0.05)
    }
}
