import SwiftUI

/// A heading above a white card of rows.
struct SettingsSection<Rows: View>: View {
    let title: String
    @ViewBuilder var rows: Rows

    init(_ title: String, @ViewBuilder rows: () -> Rows) {
        self.title = title
        self.rows = rows()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SomewhereSpacing.s3) {
            Text(title)
                .somewhereText(.heading)
                .foregroundStyle(SomewhereColor.text)
                .frame(height: SomewhereLeading.heading)
                .accessibilityAddTraits(.isHeader)
            SettingsCard { rows }
        }
    }
}

/// The white card, for rows or anything else that isn't under a heading. Wrap each thing in it
/// that isn't a `SettingRow` in `settingsRowDivider()`.
struct SettingsCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: SomewhereRadius.md, style: .continuous)
        VStack(spacing: .zero) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SomewhereColor.bg)
            .clipShape(shape)
            .overlay { shape.inset(by: -SomewhereStroke.hairline).strokeBorder(SomewhereColor.border, lineWidth: SomewhereStroke.hairline) }
    }
}

extension View {
    /// The line between this and the row above. It sits just over the top edge, so the card
    /// clips it off the first row.
    func settingsRowDivider() -> some View {
        overlay(alignment: .top) {
            SomewhereColor.ring
                .frame(height: SomewhereStroke.hairline)
                .offset(y: -SomewhereStroke.hairline)
        }
    }
}
