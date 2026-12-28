import AppKit
import SwiftUI

// Somewhere's design tokens. Every value comes from the Paper files "Nen · Design exploration" and
// "Nen · Midnight", which wins where they differ. The window's colours are in `SomewhereTheme`.
// Views use these names and never raw hex codes or point sizes, so a change here
// changes the whole app. Names follow the Paper CSS variables (`--color-surface` → `SomewhereColor.surface`).

// MARK: - Colour

/// One colour token.
struct ColorToken: Sendable, Equatable {
    let name: String
    let value: UInt32
    var opacity: Double = 1

    var color: Color { Color(nsColor: nsColor) }
    var nsColor: NSColor { NSColor(rgb: value).withAlphaComponent(opacity) }
}

extension NSColor {
    convenience init(rgb: UInt32) {
        self.init(
            srgbRed: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: 1
        )
    }
}

/// The palette: the Paper colour tokens. The interface stays neutral; saved content carries the colour.
enum SomewherePalette {
    static let bg = ColorToken(name: "bg", value: 0xFFFFFF)
    /// Cool light grey: note cards, note boxes and hovered controls.
    static let surface = ColorToken(name: "surface", value: 0xF3F5F8)
    /// The sheet inside the window, which holds the content in every theme.
    static let sheet = ColorToken(name: "sheet", value: 0xFFFFFF)
    static let border = ColorToken(name: "border", value: 0xE6E6E6)
    /// The hairline around grouped buttons and the search field on the sheet.
    static let ring = ColorToken(name: "ring", value: 0x12233C, opacity: 0.1)
    /// Icons of buttons that are off.
    static let iconOff = ColorToken(name: "icon-off", value: 0xA9B4C4)
    static let borderStrong = ColorToken(name: "border-strong", value: 0xDADADA)
    /// The small # or folder before a name on a chip.
    static let chipMark = ColorToken(name: "chip-mark", value: 0x6B778A)
    /// Under the round buttons that float over a sheet.
    static let floatingShadow = ColorToken(name: "floating-shadow", value: 0x12233C, opacity: 0.12)
    static let text = ColorToken(name: "text", value: 0x161616)
    static let textMuted = ColorToken(name: "text-muted", value: 0x566377)
    static let textSubtle = ColorToken(name: "text-subtle", value: 0xA3A3A3)
    /// Indigo: view titles, icons on the sheet, focus and selection, in every theme.
    /// Reading text stays `text`, and solid fills take the theme's `fill`.
    static let brand = ColorToken(name: "brand", value: 0x12233C)
    /// Text and icons on `brand`, or on a theme's `fill` (the selection bar, the one primary action).
    static let onDark = ColorToken(name: "on-dark", value: 0xFFFFFF)
    /// Vermilion belongs to Wisp's bookmark. The interface never uses it, not even for errors.
    static let accent = ColorToken(name: "accent", value: 0xD8402A)
    /// The slider's track, and its filled part while it is off.
    static let track = ColorToken(name: "track", value: 0xCDD3DC)
    static let trackOff = ColorToken(name: "track-off", value: 0xE4E7EC)
    /// Highlighter yellow behind the lines of a saved highlight. Only there, so a highlight reads as one.
    static let marker = ColorToken(name: "marker", value: 0xF8E7A4)

    static let all: [ColorToken] = [
        bg, sheet, surface, border, ring, iconOff, borderStrong, chipMark, floatingShadow, text, textMuted, textSubtle, brand, onDark, accent,
        track, trackOff, marker,
    ]
}

enum SomewhereColor {
    static let bg = SomewherePalette.bg.color
    static let surface = SomewherePalette.surface.color
    static let sheet = SomewherePalette.sheet.color
    static let border = SomewherePalette.border.color
    static let ring = SomewherePalette.ring.color
    static let iconOff = SomewherePalette.iconOff.color
    static let borderStrong = SomewherePalette.borderStrong.color
    static let chipMark = SomewherePalette.chipMark.color
    static let floatingShadow = SomewherePalette.floatingShadow.color
    static let text = SomewherePalette.text.color
    static let textMuted = SomewherePalette.textMuted.color
    static let textSubtle = SomewherePalette.textSubtle.color
    static let brand = SomewherePalette.brand.color
    static let onDark = SomewherePalette.onDark.color
    static let accent = SomewherePalette.accent.color
    static let track = SomewherePalette.track.color
    static let trackOff = SomewherePalette.trackOff.color
    static let marker = SomewherePalette.marker.color
}

// MARK: - Spacing, radius, size

enum SomewhereSpacing {
    static let s1: CGFloat = 4
    static let s2: CGFloat = 8
    static let s3: CGFloat = 12
    static let s4: CGFloat = 16
    static let s5: CGFloat = 24
    static let s6: CGFloat = 32
    static let s7: CGFloat = 48
    static let s8: CGFloat = 56
    static let s9: CGFloat = 80
}

enum SomewhereRadius {
    /// Anything you can click: buttons, fields, sidebar rows, tag chips, icon buttons.
    static let sm: CGFloat = 6
    /// Containers: cards, sheets, the selection bar, saved images, text boxes.
    static let md: CGFloat = 10
    /// The sheet inside the window.
    static let lg: CGFloat = 12
}

enum SomewhereContainer {
    static let sm: CGFloat = 420
    static let md: CGFloat = 720
    static let lg: CGFloat = 1000
}

enum SomewhereStroke {
    /// The single hairline used for outlines.
    static let hairline: CGFloat = 1
    /// The ring around a selected card, and the white edge around marks on pictures.
    static let ring: CGFloat = 2
    /// The slider's thumb.
    static let thumb: CGFloat = 1.5
}

enum SomewhereOpacity {
    static let full: Double = 1
    static let muted: Double = 0.6
    /// A solid fill under the pointer, as on the save card in Chrome.
    static let hovered: Double = 0.9
    /// A setting that isn't built yet, or waits on another one.
    static let unavailable: Double = 0.42
    /// The light wash on dark fills (`color-mix(--color-on-dark 12%)` in Paper).
    static let wash: Double = 0.12
}

enum SomewhereIconSize {
    static let regular: CGFloat = 20
    /// Icons of nested Spaces.
    static let nested: CGFloat = 18
    static let small: CGFloat = 14
    static let menuArrow: CGFloat = 16
}

enum SomewhereMotion {
    /// A control answering the pointer: its fill, and the give when it is pressed.
    static let press = 0.1
    static let quick = 0.15
    /// The sidebar folding to icons and back.
    static let fold = 0.25
    /// The folded sidebar opening over the grid for a look.
    static let peek = 0.2
    /// Something coming in, such as an opened save. It goes a little faster than it comes.
    static let arrive = 0.24
    static let leave = 0.16
    /// A place, a page or a save shown where another one was.
    static let fade = 0.2
    /// Things making room for each other.
    static let move = 0.32
    /// How long "Copied" stays in the place of "Copy".
    static let confirmation = 1.6
    /// Work that can end at once still shows that it was done for this long.
    static let shortestWait = 0.5

    /// How far a button gives when it is pressed. An icon is smaller, so it gives more.
    static let pressedScale: CGFloat = 0.97
    static let pressedIconScale: CGFloat = 0.9
    /// Things grow from almost their own size, never from nothing.
    static let arrivalScale: CGFloat = 0.96
    /// A chevron pointing down once what it holds is showing.
    static let chevronTurn: Double = 90
    /// One icon giving way to another in the same spot.
    static let swapScale: CGFloat = 0.6
    static let swapBlur: CGFloat = 2
    /// Side to side and back, as macOS does for a wrong password, only smaller.
    static let shake: [CGFloat] = [-5, 4, -3, 2, 0]
    static let shakeStep = 0.06
}

enum SomewhereSliderSize {
    static let width: CGFloat = 132
    static let track: CGFloat = 3
    static let thumb: CGFloat = 16
}

// MARK: - Type

enum SomewhereTextSize {
    static let xs: CGFloat = 12
    /// Shortcuts written beside what they do, such as ⌘F.
    static let key: CGFloat = 13
    static let sm: CGFloat = 14
    static let base: CGFloat = 15
    /// The heading above a group of settings.
    static let heading: CGFloat = 16
    static let lg: CGFloat = 17
    /// The words of a saved quote.
    static let quote: CGFloat = 19
    static let title: CGFloat = 22
    static let wordmark: CGFloat = 32
    static let display: CGFloat = 56
}

enum SomewhereLeading {
    static let sm: CGFloat = 20
    static let base: CGFloat = 24
    static let heading: CGFloat = 24
    static let lg: CGFloat = 26
    static let quote: CGFloat = 28
    static let title: CGFloat = 32
    static let wordmark: CGFloat = 40
    static let display: CGFloat = 66
}

enum SomewhereTracking {
    /// Em values; multiply by the font size for SwiftUI's point-based tracking.
    static let tight: CGFloat = -0.02
    static let snug: CGFloat = -0.01
    static let normal: CGFloat = 0
}

enum SomewhereFontWeight: Sendable, CaseIterable {
    case regular, medium, semibold
}

/// A complete text style: size, line height, tracking and weight.
struct SomewhereTextStyle: Sendable, Equatable {
    let size: CGFloat
    let leading: CGFloat
    let tracking: CGFloat
    let weight: SomewhereFontWeight

    func weight(_ weight: SomewhereFontWeight) -> SomewhereTextStyle {
        SomewhereTextStyle(size: size, leading: leading, tracking: tracking, weight: weight)
    }

    var font: Font { SomewhereFonts.font(size: size, weight: weight) }

    var nsFont: NSFont { SomewhereFonts.nsFont(size: size, weight: weight) }

    /// Tracking in points for SwiftUI.
    var trackingPoints: CGFloat { tracking * size }

    /// Extra space between lines so lines sit `leading` apart.
    var lineSpacing: CGFloat { max(0, leading - nsFont.somewhereLineHeight) }

    /// Display headlines, only for big moments.
    static let display = SomewhereTextStyle(size: SomewhereTextSize.display, leading: SomewhereLeading.display, tracking: SomewhereTracking.tight, weight: .medium)
    /// The app's name in About.
    static let wordmark = SomewhereTextStyle(size: SomewhereTextSize.wordmark, leading: SomewhereLeading.wordmark, tracking: SomewhereTracking.tight, weight: .medium)
    /// View titles.
    static let title = SomewhereTextStyle(size: SomewhereTextSize.title, leading: SomewhereLeading.title, tracking: SomewhereTracking.normal, weight: .medium)
    /// A save's own title, in the inspector.
    static let itemTitle = SomewhereTextStyle(size: SomewhereTextSize.title, leading: SomewhereLeading.title, tracking: SomewhereTracking.snug, weight: .semibold)
    /// A saved quote on its card, larger and heavier so quotes read apart from highlights and notes.
    static let quote = SomewhereTextStyle(size: SomewhereTextSize.quote, leading: SomewhereLeading.quote, tracking: SomewhereTracking.normal, weight: .medium)
    /// A saved highlight in the detail view.
    static let passage = SomewhereTextStyle(size: SomewhereTextSize.title, leading: SomewhereLeading.title, tracking: SomewhereTracking.normal, weight: .regular)
    static let lg = SomewhereTextStyle(size: SomewhereTextSize.lg, leading: SomewhereLeading.lg, tracking: SomewhereTracking.normal, weight: .regular)
    static let heading = SomewhereTextStyle(size: SomewhereTextSize.heading, leading: SomewhereLeading.heading, tracking: SomewhereTracking.normal, weight: .semibold)
    static let base = SomewhereTextStyle(size: SomewhereTextSize.base, leading: SomewhereLeading.base, tracking: SomewhereTracking.normal, weight: .regular)
    /// Interface text: controls, rows, labels.
    static let sm = SomewhereTextStyle(size: SomewhereTextSize.sm, leading: SomewhereLeading.sm, tracking: SomewhereTracking.normal, weight: .regular)
    static let key = SomewhereTextStyle(size: SomewhereTextSize.key, leading: SomewhereLeading.sm, tracking: SomewhereTracking.normal, weight: .regular)
    static let xs = SomewhereTextStyle(size: SomewhereTextSize.xs, leading: SomewhereLeading.sm, tracking: SomewhereTracking.normal, weight: .regular)
}

extension NSFont {
    /// The height SwiftUI gives a line, which rounds each part by itself.
    var somewhereLineHeight: CGFloat { ascender.rounded() - descender.rounded() + leading.rounded() }
}

extension View {
    /// Applies a Somewhere text style: font, tracking and line height.
    func somewhereText(_ style: SomewhereTextStyle) -> some View {
        font(style.font)
            .tracking(style.trackingPoints)
            .lineSpacing(style.lineSpacing)
    }
}

// MARK: - Controls

/// Inside a sidebar row.
enum SomewhereRowSpacing {
    static let libraryHeight: CGFloat = 34
    static let libraryInset: CGFloat = 11
    static let libraryIcon: CGFloat = 18
    static let libraryGap: CGFloat = 9
    static let libraryRadius: CGFloat = 8
    static let count = SomewhereTextStyle(size: 11, leading: 16, tracking: SomewhereTracking.normal, weight: .medium)
    static let leading: CGFloat = 10
    static let trailing: CGFloat = SomewhereSpacing.s3
    static let gap: CGFloat = 10
    static let nestedGap: CGFloat = SomewhereSpacing.s2
    /// How far nested rows sit in, and the line beside them.
    static let nestedIndent: CGFloat = 30
    static let nestedLine: CGFloat = 19
}

/// A button in a `SomewhereButtonGroup`.
enum SomewhereGroupSize {
    static let onSheet = CGSize(width: 36, height: 32)
    static let onWindow = CGSize(width: 32, height: 28)
}

/// A tag or Space chip.
enum SomewhereChipSize {
    static let padding: CGFloat = 10
    /// Between the mark and the name.
    static let gap: CGFloat = 6
    /// Between one chip and the next.
    static let spacing: CGFloat = 6
    /// The end of the chip that fades to white behind the remove cross.
    static let fade: CGFloat = 38
}

/// A round button floating over a sheet.
enum SomewhereFloatingSize {
    static let side: CGFloat = 40
    static let inset: CGFloat = 14
    static let shadowRadius: CGFloat = 3
    static let shadowOffset: CGFloat = 1
}

enum SomewhereSwitchSize {
    static let track = CGSize(width: 40, height: 24)
    static let knob: CGFloat = 20
}

/// One key of a shortcut, on the sheet.
enum SomewhereKeyCapSize {
    static let side: CGFloat = 32
    static let large: CGFloat = 48
}

/// Controls come in two heights: regular (36) and small (28).
enum SomewhereControlSize: Sendable, CaseIterable {
    case regular, small

    var verticalPadding: CGFloat {
        switch self {
        case .regular: SomewhereSpacing.s2
        case .small: SomewhereSpacing.s1
        }
    }

    var horizontalPadding: CGFloat {
        switch self {
        case .regular: SomewhereSpacing.s4
        case .small: SomewhereSpacing.s3
        }
    }

    var textStyle: SomewhereTextStyle { .sm }

    var height: CGFloat { textStyle.leading + verticalPadding * 2 }

    var iconSize: CGFloat { SomewhereIconSize.regular }
}

enum LibraryAccent {
    static let quotePaper = ColorToken(name: "quote-paper", value: 0xE4EDDA).color
    static let quoteInk = ColorToken(name: "quote-ink", value: 0x263924).color
    static let notePaper = ColorToken(name: "note-paper", value: 0xEDF0F7).color
    static let ink = ColorToken(name: "library-ink", value: 0x2149AC).color
    static let wash = SomewhereTheme.daylight.selected.color
    static let accent = SomewhereTheme.daylight.fill.color
    static let line = ColorToken(name: "library-line", value: 0xE4E6EA).color
    static let search = ColorToken(name: "library-search", value: 0xF5F6F8).color
}
