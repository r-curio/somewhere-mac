import Observation
import SwiftUI

/// The colour the window wears. The sheet inside it is the same in every theme; only the window
/// around it, what is drawn on the window, and solid fills such as the primary button change.
/// Every value comes from the Paper file "Nen · Midnight", board "Icons, sidebar in every theme".
enum SomewhereTheme: String, CaseIterable, Sendable {
    case midnight, denim, aizome, sumi, sakura

    var name: String {
        switch self {
        case .midnight: String(localized: "Midnight")
        case .denim: String(localized: "Denim")
        case .aizome: String(localized: "Aizome")
        case .sumi: String(localized: "Sumi")
        case .sakura: String(localized: "Sakura")
        }
    }

    /// Whether the window is dark, so macOS draws its buttons, menus and alerts to match.
    var isDark: Bool { self != .sakura }

    /// The window itself, behind the sidebar and around the sheet.
    var window: ColorToken {
        switch self {
        case .midnight: token("window", 0x12233C)
        case .denim: token("window", 0x3A5378)
        case .aizome: token("window", 0x1B4350)
        case .sumi: token("window", 0x1E2127)
        case .sakura: token("window", 0xF0C4CE)
        }
    }

    /// Text on the window.
    var onWindow: ColorToken { token("on-window", isDark ? 0xF5F0E6 : 0x3A1523) }

    /// Counts, headings and quiet actions on the window.
    var onWindowMuted: ColorToken {
        switch self {
        case .midnight: token("on-window-muted", 0xA8B6CB)
        case .denim: token("on-window-muted", 0xD0D9E5)
        case .aizome: token("on-window-muted", 0xB4CACF)
        case .sumi: token("on-window-muted", 0xABAFB8)
        case .sakura: token("on-window-muted", 0x75394E)
        }
    }

    /// Icons on the window.
    var onWindowIcon: ColorToken { token("on-window-icon", isDark ? 0xF5F0E6 : 0x5B2138) }

    /// Behind the current place in the sidebar.
    var selected: ColorToken { token("selected", 0xFFFFFF, isDark ? 0.12 : 0.5) }

    /// Behind grouped buttons on the window.
    var group: ColorToken { token("group", 0xFFFFFF, isDark ? 0.1 : 0.5) }

    /// Behind a hovered row.
    var wash: ColorToken { token("wash", 0xFFFFFF, isDark ? 0.06 : 0.3) }

    /// The unsorted dot on the window. Lighter on the mid-tone windows, where the usual
    /// vermilion sinks in.
    var unsorted: ColorToken {
        switch self {
        case .midnight, .sumi: token("unsorted", 0xD8402A)
        case .denim, .aizome: token("unsorted", 0xFF7B63)
        case .sakura: token("unsorted", 0xC9301C)
        }
    }

    /// The same dot on a hovered or selected row, whose wash would otherwise swallow it.
    var unsortedOnWash: ColorToken {
        switch self {
        case .midnight, .sumi: token("unsorted-on-wash", 0xFF7B63)
        case .denim, .aizome: token("unsorted-on-wash", 0xFFA896)
        case .sakura: token("unsorted-on-wash", 0xC9301C)
        }
    }

    /// The faint impression of Wisp at the foot of the sidebar.
    var stamp: ColorToken { isDark ? token("stamp", 0xFFFFFF, 0.05) : token("stamp", 0x5B2138, 0.07) }

    /// The line beside the Spaces inside another.
    var line: ColorToken { isDark ? token("line", 0xFFFFFF, 0.2) : token("line", 0x5B2138, 0.2) }

    /// A Space's icon on the window.
    func space(_ colour: SpaceColour) -> ColorToken {
        // A little lighter on Denim, where the usual purple fades on the selected row.
        if self == .denim, colour == .purple { return token("space-purple", 0xCDBAED) }
        guard !isDark else { return Self.pastel(colour) }
        return switch colour {
        case .orange: token("space-orange", 0x9A5B12)
        case .yellow: token("space-yellow", 0x7A6408)
        case .green: token("space-green", 0x2F6B4A)
        case .teal: token("space-teal", 0x1F6B68)
        case .blue: token("space-blue", 0x2A5F94)
        case .purple: token("space-purple", 0x6B4BA3)
        case .pink: token("space-pink", 0xA03468)
        case .grey: token("space-grey", 0x566377)
        }
    }

    /// The shades on dark windows and in the icon picker.
    static func pastel(_ colour: SpaceColour) -> ColorToken {
        switch colour {
        case .orange: ColorToken(name: "space-orange", value: 0xEBB567)
        case .yellow: ColorToken(name: "space-yellow", value: 0xE8DC84)
        case .green: ColorToken(name: "space-green", value: 0x9CCFA7)
        case .teal: ColorToken(name: "space-teal", value: 0x86D0CC)
        case .blue: ColorToken(name: "space-blue", value: 0x9CC8F0)
        case .purple: ColorToken(name: "space-purple", value: 0xC6B0EA)
        case .pink: ColorToken(name: "space-pink", value: 0xF0A8C8)
        case .grey: ColorToken(name: "space-grey", value: 0xB9C2CF)
        }
    }

    /// A solid fill on the sheet: the primary button and switches that are on. The window colour,
    /// except on Sakura, where white text would not be readable on it.
    var fill: ColorToken { isDark ? token("fill", window.value) : token("fill", 0x5B2138) }

    var tokens: [ColorToken] {
        [window, onWindow, onWindowMuted, onWindowIcon, selected, group, wash, unsorted, unsortedOnWash, line, stamp, fill]
    }

    private func token(_ name: String, _ value: UInt32, _ opacity: Double = 1) -> ColorToken {
        ColorToken(name: name, value: value, opacity: opacity)
    }
}

/// The theme in use, remembered between launches. Views read it from the environment.
@MainActor
@Observable
final class ThemeStore {
    static let shared = ThemeStore()
    static let key = "Theme"

    var theme: SomewhereTheme {
        didSet { defaults.set(theme.rawValue, forKey: Self.key) }
    }

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        theme = defaults.string(forKey: Self.key).flatMap(SomewhereTheme.init) ?? .midnight
    }
}

extension EnvironmentValues {
    @Entry var somewhereTheme = SomewhereTheme.midnight
}
