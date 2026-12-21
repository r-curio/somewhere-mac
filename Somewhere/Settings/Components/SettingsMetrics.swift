import Foundation

/// Sizes from the Paper page "Settings variants".
enum SettingsMetrics {
    static let columnWidth = SomewhereSpacing.s9 * 10
    static let sectionGap = SomewhereSpacing.s6 + SomewhereSpacing.s2
    static let rowHeight = SomewhereSpacing.s8 + SomewhereSpacing.s4
    static let rowPadding = SomewhereSpacing.s4 + SomewhereSpacing.s1
    static let toolbarHeight = SomewhereSpacing.s8
    static let toolbarPadding = SomewhereSpacing.s4 + SomewhereSpacing.s1
    static let searchWidth = SomewhereSpacing.s9 * 3
    /// What the search field shrinks to in a small window.
    static let minSearchWidth = SomewhereSpacing.s9 * 1.5
    /// Narrower than this, ⌘F would cover the words.
    static let searchHintWidth = SomewhereSpacing.s9 * 2.25
    static let searchGap = SomewhereSpacing.s1 * 1.5
}
