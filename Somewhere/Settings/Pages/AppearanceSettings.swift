import SwiftUI

// "Play videos on hover" is the rest of #57, once videos play in the grid (#13).

extension Setting {
    static let theme = Setting(
        id: "theme", page: .appearance, title: String(localized: "Theme"),
        summary: String(localized: "Choose the colour of the window"), keywords: String(localized: "color dark light")
    )
    static let playVideosOnHover = Setting(
        id: "playVideosOnHover", page: .appearance, title: String(localized: "Play videos on hover"),
        summary: String(localized: "Videos stay still until you point at them"), isAvailable: false
    )
    static let cardSize = Setting(
        id: "cardSize", page: .appearance, title: String(localized: "Card size"),
        summary: String(localized: "How large saves appear in the grid"), isAvailable: false
    )
    static let titlesOnCards = Setting(
        id: "titlesOnCards", page: .appearance, title: String(localized: "Titles on cards"),
        summary: String(localized: "Show the title under each save"), isAvailable: false
    )
    static let font = Setting(
        id: "font", page: .appearance, title: String(localized: "Font"),
        summary: String(localized: "Choose the typeface Somewhere uses"), isAvailable: false
    )

    static let appearance = [theme, playVideosOnHover, cardSize, titlesOnCards, font]
}

struct AppearanceSettings: View {
    let navigation: SettingsNavigation
    @Bindable var themes = ThemeStore.shared

    var body: some View {
        SettingsSection(String(localized: "Theme")) {
            ThemePicker(selection: $themes.theme, navigation: navigation)
                .settingsRowDivider()
                .id(Setting.theme.id)
        }
        SettingsSection(String(localized: "Library")) {
            SettingRow(.playVideosOnHover) { SomewhereSwitch(Setting.playVideosOnHover.title, isOn: .constant(false)) }
            SettingRow(.cardSize) { SomewhereMenuValue(String(localized: "Medium")) }
            SettingRow(.titlesOnCards) { SomewhereSwitch(Setting.titlesOnCards.title, isOn: .constant(false)) }
            SettingRow(.font) { SomewhereMenuValue(String(localized: "Zen Old Mincho")) }
        }
    }
}
