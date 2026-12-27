import Testing
@testable import Somewhere

struct ThemePickerTests {
    @Test func arrowsMoveAlongTheRowAndStopAtTheEnds() {
        func move(_ theme: SomewhereTheme, _ key: LibraryKey) -> SomewhereTheme? { ThemePicker.theme(from: theme, toward: key, columns: 5) }
        #expect(move(.midnight, .right) == .denim)
        #expect(move(.blush, .left) == .graphite)
        #expect(move(.midnight, .left) == nil)
        #expect(move(.blush, .right) == nil)
        // One row, so these are left for scrolling.
        #expect(move(.lagoon, .up) == nil && move(.lagoon, .down) == nil)
    }

    @Test func arrowsMoveBetweenRowsInASmallWindow() {
        func move(_ theme: SomewhereTheme, _ key: LibraryKey) -> SomewhereTheme? { ThemePicker.theme(from: theme, toward: key, columns: 3) }
        #expect(move(.midnight, .down) == .graphite)
        #expect(move(.blush, .up) == .denim)
        #expect(move(.lagoon, .right) == .graphite)
        #expect(move(.lagoon, .down) == nil)
    }

    @Test func namesWrapBeforeTheyStopFitting() {
        let padding = SettingsMetrics.rowPadding * 2
        #expect(ThemePicker.columns(in: SettingsMetrics.columnWidth - padding) == 5)
        // The narrowest the window goes.
        #expect(ThemePicker.columns(in: SomewhereContainer.sm - SomewhereSpacing.s6 * 2 - padding) == 3)
    }

    /// The ring marks the chosen theme, so it has to show on the white card in every one.
    @Test(arguments: SomewhereTheme.allCases)
    func theRingShowsOnWhite(theme: SomewhereTheme) {
        #expect(RGB(theme.fill).contrast(with: RGB(SomewherePalette.bg)) >= 3)
    }
}
