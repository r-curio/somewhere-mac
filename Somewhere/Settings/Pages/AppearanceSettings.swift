import SwiftUI

extension Setting {
    static let theme = Setting(
        id: "theme", page: .appearance, title: String(localized: "Theme"),
        summary: String(localized: "Choose the colour of the window"), keywords: String(localized: "color dark light")
    )
    static let playVideosOnHover = Setting(
        id: "playVideosOnHover", page: .appearance, title: String(localized: "Play videos on hover"),
        summary: String(localized: "Play videos and GIFs in the grid while you point at them"), keywords: String(localized: "autoplay animation")
    )

    static let appearance = [theme, playVideosOnHover]
}

struct AppearanceSettings: View {
    let navigation: SettingsNavigation
    @Bindable var themes = ThemeStore.shared
    @AppStorage(CardMotion.settingKey) private var playsOnHover = true

    var body: some View {
        SettingsSection(String(localized: "Theme")) {
            ThemePicker(selection: $themes.theme, navigation: navigation)
                .settingsRowDivider()
                .id(Setting.theme.id)
        }
        SettingsSection(String(localized: "Library")) {
            SettingRow(.playVideosOnHover) { SomewhereSwitch(Setting.playVideosOnHover.title, isOn: $playsOnHover) }
        }
    }
}
