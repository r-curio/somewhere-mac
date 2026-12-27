import SwiftUI

/// What a search found, under the name of the page each setting is on.
struct SettingsResults: View {
    let navigation: SettingsNavigation

    var body: some View {
        let results = navigation.results
        if results.isEmpty {
            Text("Nothing matches “\(navigation.query.trimmingCharacters(in: .whitespaces))”")
                .somewhereText(.title)
                .foregroundStyle(SomewhereColor.brand)
                .padding(SettingsMetrics.sectionGap)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        } else {
            ScrollViewReader { scroll in
                SettingsColumn {
                    ForEach(SettingsPage.allCases.filter { page in results.contains { $0.page == page } }) { page in
                        SettingsSection(page.title) {
                            ForEach(results.filter { $0.page == page }) { setting in
                                ResultRow(setting: setting, isHighlighted: setting.id == navigation.highlighted) {
                                    navigation.show(setting)
                                }
                            }
                        }
                    }
                }
                .onChange(of: navigation.highlighted) {
                    if let id = navigation.highlighted { scroll.scrollTo(id) }
                }
            }
        }
    }
}

private struct ResultRow: View {
    let setting: Setting
    let isHighlighted: Bool
    let open: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: open) {
            HStack(spacing: SomewhereSpacing.s4) {
                SettingWords(title: setting.title, summary: setting.summary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if !setting.isAvailable {
                    Text("Coming later")
                        .somewhereText(.sm)
                        .foregroundStyle(SomewhereColor.textMuted)
                }
                SomewhereIcon(.rightLine)
                    .foregroundStyle(SomewhereColor.textMuted)
            }
            .padding(.vertical, SomewhereSpacing.s3)
            .padding(.horizontal, SettingsMetrics.rowPadding)
            .frame(minHeight: SettingsMetrics.rowHeight)
            .background((isHighlighted || isHovered ? SomewhereColor.surface : .clear).animation(.somewherePress, value: isHighlighted || isHovered))
            .contentShape(Rectangle())
        }
        .buttonStyle(.somewherePress)
        .settingsRowDivider()
        .onHover { isHovered = $0 }
        .id(setting.id)
        .accessibilityAddTraits(isHighlighted ? .isSelected : [])
    }
}
