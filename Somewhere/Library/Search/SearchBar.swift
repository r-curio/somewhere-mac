import SwiftUI

/// The search field in the toolbar, with the number of saves found.
struct SearchField: View {
    @Bindable var model: LibraryModel
    /// Set by the toolbar to open the field where only its icon fits, and cleared once the
    /// field has lost the keyboard.
    @Binding var isSearching: Bool

    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: SomewhereSpacing.s1 + LibraryMetrics.rowGap) {
            SomewhereIcon(.search2Line)
                .foregroundStyle(SomewhereColor.brand)
                .accessibilityHidden(true)
            TextField(text: $model.query.text, prompt: Text("Search").foregroundStyle(SomewhereColor.textMuted)) { Text(label) }
                .textFieldStyle(.plain)
                .somewhereText(.sm)
                .foregroundStyle(SomewhereColor.text)
                .focused($isFocused)
                .frame(maxWidth: .infinity)
                .onChange(of: model.query.text) { takeHexCode(digits: 6...6) }
                .onSubmit(submit)
                .onKeyPress(.escape) {
                    cancel()
                    return .handled
                }
                // macOS may send Esc as a cancel command instead of a key press.
                .onExitCommand(perform: cancel)
                .onKeyPress(.downArrow) { moveCursor(by: 1) }
                .onKeyPress(.upArrow) { moveCursor(by: -1) }
                .onKeyPress(.delete) { removeLastFilter() }
            if model.query.isActive {
                FoundCount(model: model)
                Button { model.clearSearch() } label: {
                    SomewhereIcon(.closeLine, size: SomewhereIconSize.small)
                        .foregroundStyle(SomewhereColor.textMuted)
                        .frame(width: SomewhereIconSize.regular, height: SomewhereIconSize.regular)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.somewhereIconPress)
                .accessibilityLabel("Clear search")
                .help("Clear search")
                .transition(.somewhereSwap)
            } else {
                hint("⌘F").accessibilityHidden(true)
            }
        }
        .lineLimit(1)
        .padding(.leading, SomewhereSpacing.s2 + LibraryMetrics.rowGap)
        .padding(.trailing, SomewhereSpacing.s3)
        .frame(height: SomewhereControlSize.regular.height)
        .background(RoundedRectangle(cornerRadius: SomewhereRadius.md, style: .continuous).fill(SomewhereColor.bg))
        .overlay {
            RoundedRectangle(cornerRadius: SomewhereRadius.md + SomewhereStroke.hairline, style: .continuous)
                .strokeBorder(isFocused ? SomewhereColor.brand : SomewhereColor.ring, lineWidth: SomewhereStroke.hairline)
                .padding(-SomewhereStroke.hairline)
                .animation(.somewhereQuick, value: isFocused)
        }
        .contentShape(Rectangle())
        .onTapGesture { isFocused = true }
        .onAppear {
            // A turn later, when the field is in the window.
            if isSearching { DispatchQueue.main.async { isFocused = true } }
        }
        .onChange(of: model.searchFocusRequests) { isFocused = true }
        .onChange(of: isFocused) { isSearching = isFocused }
        // Hands the keyboard to the detail view.
        .onChange(of: model.openItemID) { if model.openItemID != nil { isFocused = false } }
    }

    private func hint(_ text: String) -> some View {
        Text(text)
            .somewhereText(.key)
            .foregroundStyle(SomewhereColor.textMuted)
            .fixedSize()
    }

    /// Says to VoiceOver what will be searched: the place that is open, unless that is everything.
    private var label: String {
        switch model.section {
        case .inbox, .all, .tags: String(localized: "Search your library")
        case .favorites, .trash, .space, .tag: String(localized: "Search \(model.title(for: model.section))")
        }
    }

    private func cancel() {
        if model.query.isActive { model.clearSearch() } else { isFocused = false }
    }

    private func submit() {
        if takeHexCode(digits: 3...6) { return }
        if model.showsResultList, let id = model.currentResult(in: model.visibleItems) { model.open(id) }
    }

    /// A pasted or typed colour such as "#F2A03D" becomes a colour filter. Three digits could be
    /// the start of six, so those wait for Return.
    @discardableResult private func takeHexCode(digits: ClosedRange<Int>) -> Bool {
        let text = model.query.text.trimmingCharacters(in: .whitespaces)
        guard text.hasPrefix("#"), digits.contains(text.count - 1), let hex = HexColour.parse(text) else { return false }
        // "#facade" may be the start of a tag, as the sidebar writes them.
        let name = text.dropFirst()
        if model.tagCounts.contains(where: { $0.name.range(of: name, options: [.anchored, .caseInsensitive]) != nil }) { return false }
        model.query.text = ""
        model.query.colour = hex
        return true
    }

    private func moveCursor(by offset: Int) -> KeyPress.Result {
        if model.showsResultList {
            model.moveCursor(by: offset)
        } else if offset > 0 {
            // Down from the field goes into the grid.
            isFocused = false
            model.moveSelection(.down, extending: false)
        }
        return .handled
    }

    private func removeLastFilter() -> KeyPress.Result {
        guard model.query.text.isEmpty, let last = LibraryQuery.Filter.allCases.last(where: model.query.has) else { return .ignored }
        model.query.clear(last)
        return .handled
    }
}

/// The number of saves found.
struct FoundCount: View {
    let model: LibraryModel

    var body: some View {
        let count = model.visibleItems.count
        Text(count.formatted())
            .somewhereText(.key)
            .monospacedDigit()
            .foregroundStyle(SomewhereColor.textMuted)
            .fixedSize()
            .contentTransition(.numericText(value: Double(count)))
            .animatesLayout(.somewhereQuick, with: count)
            .accessibilityLabel(count == 1 ? Text("1 save") : Text("\(count) saves"))
    }
}
