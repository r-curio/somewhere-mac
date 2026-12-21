import Foundation

/// A page in Settings, in sidebar order.
enum SettingsPage: String, CaseIterable, Identifiable {
    case general, appearance, sync, ai, about
    /// Opened from About.
    case credits

    /// The pages in the sidebar, which leaves out Credits.
    static let allCases: [SettingsPage] = [.general, .appearance, .sync, .ai, .about]

    /// The row that stays selected in the sidebar.
    var sidebarPage: SettingsPage { self == .credits ? .about : self }

    var id: Self { self }

    var title: String {
        switch self {
        case .general: String(localized: "General")
        case .appearance: String(localized: "Appearance")
        case .sync: String(localized: "Sync")
        case .ai: String(localized: "AI")
        case .about: String(localized: "About")
        case .credits: String(localized: "Credits")
        }
    }

    var icon: SomewhereIconName {
        switch self {
        case .general: .hauntedSettings
        case .appearance: .hauntedPalette
        case .sync: .hauntedCloud
        case .ai: .hauntedSparkles
        case .about, .credits: .hauntedInformation
        }
    }
}

/// One setting: what its row says, and what search finds it by. Each page's file declares its
/// own, and `all` joins them.
struct Setting: Identifiable, Equatable {
    /// Also where search scrolls to, so it has to be unique across pages.
    let id: String
    let page: SettingsPage
    let title: String
    let summary: String
    /// Other words someone might look for it by, separated by spaces.
    var keywords = ""
    /// False for a setting that is planned for later or waits on another one. It is shown greyed out.
    var isAvailable = true

    static let all: [Setting] = general + appearance + sync + ai + about

    /// The settings matching every word typed, in page order. Short words have to start a word,
    /// or "AI" would find "daily".
    static func matching(_ query: String, in settings: [Setting] = all) -> [Setting] {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return [] }
        return settings.filter { setting in
            let text = [setting.title, setting.page.title, setting.keywords].joined(separator: " ")
            let names = text.split(whereSeparator: \.isWhitespace)
            return words.allSatisfy { word in
                names.contains { name in
                    let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
                    return name.range(of: word, options: word.count < 3 ? options.union(.anchored) : options) != nil
                }
            }
        }
    }
}
