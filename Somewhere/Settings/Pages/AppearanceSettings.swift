import SwiftUI

extension Setting {
    static let playVideosOnHover = Setting(
        id: "playVideosOnHover", page: .appearance, title: String(localized: "Play videos on hover"),
        summary: String(localized: "Play videos and GIFs in the grid while you point at them"), keywords: String(localized: "autoplay animation")
    )

    static let appearance = [playVideosOnHover]
}

struct AppearanceSettings: View {
    let navigation: SettingsNavigation
    @AppStorage(CardMotion.settingKey) private var playsOnHover = true

    var body: some View {
        SettingsSection(String(localized: "Library")) {
            SettingRow(.playVideosOnHover) { SomewhereSwitch(Setting.playVideosOnHover.title, isOn: $playsOnHover) }
        }
    }
}
