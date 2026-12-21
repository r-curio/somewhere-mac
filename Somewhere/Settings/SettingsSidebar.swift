import SwiftUI

/// Back to the library, then the pages.
struct SettingsSidebar: View {
    let navigation: SettingsNavigation

    @State private var height: CGFloat = 0
    @State private var rowsHeight: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: LibraryMetrics.rowGap) {
            Button { navigation.close() } label: {
                SomewhereSidebarRow(title: String(localized: "Back"), leading: .icon(.leftLine), isQuiet: true)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Back to library")
            .padding(.top, SomewhereSpacing.s3)
            .padding(.bottom, SomewhereSpacing.s4 + SomewhereSpacing.s1)
            ForEach(SettingsPage.allCases) { page in
                Button { navigation.show(page) } label: {
                    SomewhereSidebarRow(title: page.title, leading: .icon(page.icon), isSelected: page == navigation.page.sidebarPage)
                }
                .buttonStyle(.plain)
            }
        }
        // Below the window buttons.
        .padding(.top, LibraryMetrics.titleBarInset + LibraryMetrics.titleBarHeight + LibraryMetrics.rowGap)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { rowsHeight = $0 }
        .frame(maxHeight: .infinity, alignment: .top)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        .background(alignment: .bottomLeading) {
            if rowsHeight + LibraryMetrics.stampHeight <= height { SidebarStamp() }
        }
    }
}
