import SwiftUI

/// Level with the library's toolbar: back and forward, the page's name, and search.
struct SettingsToolbar: View {
    @Bindable var navigation: SettingsNavigation

    var body: some View {
        HStack(spacing: SomewhereSpacing.s3) {
            SomewhereButtonGroup {
                SomewhereGroupButton(String(localized: "Back"), icon: .leftLine) { navigation.goBack() }
                SomewhereGroupButton(String(localized: "Forward"), icon: .rightLine) { navigation.goForward() }
                    .disabled(!navigation.canGoForward)
            }
            Text(navigation.isSearching ? String(localized: "Search") : navigation.page.title)
                .somewhereText(.title)
                .foregroundStyle(SomewhereColor.brand)
                .lineLimit(1)
                .fixedSize()
                // Centres the letters rather than their line, which sits low in this font.
                .padding(.bottom, SomewhereSpacing.s1)
                .padding(.leading, SomewhereSpacing.s1)
                .accessibilityAddTraits(.isHeader)
                .fadesIn(with: navigation.isSearching ? nil : navigation.page)
            Spacer(minLength: .zero)
            SettingsSearchField(navigation: navigation)
                .frame(minWidth: SettingsMetrics.minSearchWidth, maxWidth: SettingsMetrics.searchWidth)
        }
        .padding(.horizontal, SettingsMetrics.toolbarPadding)
        .frame(height: SettingsMetrics.toolbarHeight)
        .overlay(alignment: .bottom) { SomewhereColor.ring.frame(height: SomewhereStroke.hairline) }
    }
}

private struct SettingsSearchField: View {
    @Bindable var navigation: SettingsNavigation

    @FocusState private var isFocused: Bool
    @State private var width: CGFloat = 0

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: SomewhereRadius.md, style: .continuous)
        HStack(spacing: SettingsMetrics.searchGap) {
            SomewhereIcon(.search2Line)
                .foregroundStyle(SomewhereColor.brand)
                .accessibilityHidden(true)
            TextField(text: $navigation.query, prompt: Text("Search settings").foregroundStyle(SomewhereColor.textMuted)) {
                Text("Search settings")
            }
            .textFieldStyle(.plain)
            .focused($isFocused)
            .onSubmit { navigation.openHighlighted() }
            .onExitCommand {
                if navigation.query.isEmpty { isFocused = false } else { navigation.query = "" }
            }
            .onKeyPress(.downArrow) { move(by: 1) }
            .onKeyPress(.upArrow) { move(by: -1) }
            if !navigation.query.isEmpty {
                Button { navigation.query = "" } label: {
                    SomewhereIcon(.closeCircleFill)
                        .foregroundStyle(SomewhereColor.textSubtle)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.somewhereIconPress)
                .accessibilityLabel("Clear search")
                .help("Clear search")
                .transition(.somewhereSwap)
            } else if !isFocused, width >= SettingsMetrics.searchHintWidth {
                Text(verbatim: "⌘F")
                    .somewhereText(.key)
                    .foregroundStyle(SomewhereColor.textMuted)
                    .accessibilityHidden(true)
            }
        }
        .somewhereText(.sm)
        .foregroundStyle(SomewhereColor.text)
        .lineLimit(1)
        .padding(.leading, SomewhereRowSpacing.leading)
        .padding(.trailing, SomewhereSpacing.s3)
        .frame(height: SomewhereControlSize.regular.height)
        .background(shape.fill(SomewhereColor.bg))
        .overlay {
            shape.inset(by: -SomewhereStroke.hairline)
                .strokeBorder(isFocused ? SomewhereColor.brand : SomewhereColor.ring, lineWidth: SomewhereStroke.hairline)
                .animation(.somewhereQuick, value: isFocused)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .contentShape(shape)
        .onTapGesture { isFocused = true }
        .onChange(of: navigation.searchFocusRequests) { isFocused = true }
        // A result opened with Return hands the keyboard back, so Esc leaves Settings.
        .onChange(of: navigation.revealed) { if navigation.revealed != nil { isFocused = false } }
    }

    private func move(by offset: Int) -> KeyPress.Result {
        navigation.moveHighlight(by: offset)
        return .handled
    }
}
