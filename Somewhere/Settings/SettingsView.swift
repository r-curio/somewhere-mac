import SwiftUI

/// Settings, over the whole library window: its own sidebar on the left, and a page of settings
/// on the sheet. The sidebar is always there, even when the library's is hidden, since it is the
/// way to the pages and back.
struct SettingsView: View {
    @Bindable var navigation: SettingsNavigation

    @Environment(\.somewhereTheme) private var theme

    var body: some View {
        HStack(spacing: LibraryMetrics.sheetInset) {
            SettingsSidebar(navigation: navigation)
                .frame(width: LibraryMetrics.sidebarWidth)
            VStack(spacing: .zero) {
                SettingsToolbar(navigation: navigation)
                Group {
                    if navigation.isSearching {
                        SettingsResults(navigation: navigation).transition(.identity)
                    } else {
                        // A page opens at its top.
                        page.id(navigation.page).transition(.identity)
                    }
                }
                .fadesIn(with: navigation.isSearching ? nil : navigation.page)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(SomewhereColor.sheet)
            .clipShape(RoundedRectangle(cornerRadius: SomewhereRadius.lg, style: .continuous))
            // The sheet is light in every theme, whatever the window around it.
            .environment(\.colorScheme, .light)
        }
        .padding(LibraryMetrics.sheetInset)
        // Into the title bar, level with the window buttons.
        .ignoresSafeArea(edges: .top)
        .background(theme.window.color.ignoresSafeArea())
    }

    private var page: some View {
        ScrollViewReader { scroll in
            SettingsColumn {
                switch navigation.page {
                case .general: GeneralSettings(recorder: navigation.recorder)
                case .appearance: AppearanceSettings(navigation: navigation)
                case .ai: AISettings()
                case .about: AboutSettings(navigation: navigation)
                case .credits: CreditsSettings()
                }
            }
            .onChange(of: navigation.revealed, initial: true) {
                guard let id = navigation.revealed else { return }
                // A turn later, when the page has been laid out.
                DispatchQueue.main.async {
                    scroll.scrollTo(id, anchor: .center)
                    navigation.revealed = nil
                }
            }
        }
    }
}

/// The scrolling column every page's sections sit in.
struct SettingsColumn<Sections: View>: View {
    @ViewBuilder var sections: Sections

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SettingsMetrics.sectionGap) { sections }
                .frame(maxWidth: SettingsMetrics.columnWidth)
                .padding(.vertical, SettingsMetrics.sectionGap)
                .padding(.horizontal, LibraryMetrics.contentPadding)
                .frame(maxWidth: .infinity)
        }
    }
}
