import SwiftUI

/// Back to the library, then the pages.
struct SettingsSidebar: View {
    let navigation: SettingsNavigation

    var body: some View {
        VStack(alignment: .leading, spacing: LibraryMetrics.rowGap) {
            Button { navigation.close() } label: {
                SomewhereSidebarRow(title: String(localized: "Back"), leading: .icon(.leftLine), isQuiet: true)
            }
            .buttonStyle(.somewherePress)
            .accessibilityLabel("Back to library")
            .padding(.top, SomewhereSpacing.s3)
            .padding(.bottom, SomewhereSpacing.s4 + SomewhereSpacing.s1)
            ForEach(SettingsPage.allCases) { page in
                Button { navigation.show(page) } label: {
                    SomewhereSidebarRow(title: page.title, leading: .icon(page.icon), isSelected: page == navigation.page.sidebarPage)
                }
                .buttonStyle(.somewherePress)
            }
        }
        // Below the window buttons.
        .padding(.top, LibraryMetrics.titleBarInset + LibraryMetrics.titleBarHeight + LibraryMetrics.rowGap)
        .frame(maxHeight: .infinity, alignment: .top)
    }
}
