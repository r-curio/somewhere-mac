import SwiftUI

/// Something made by others that ships inside Somewhere, and the file in the bundle with its licence.
struct Credit: Identifiable, Equatable {
    let name: String
    /// What it does in Somewhere.
    let summary: String
    let licence: String
    let file: String
    /// Fonts keep their licence beside them.
    var folder: String?
    /// The name Swift Package Manager knows it by, if it is a package.
    var package: String?

    var id: String { name }

    /// The whole licence, word for word.
    var text: String? {
        Bundle.main.url(forResource: file, withExtension: "txt", subdirectory: folder)
            .flatMap { try? String(contentsOf: $0, encoding: .utf8) }?
            .trimmingCharacters(in: .newlines)
    }

    /// A new package or font needs an entry here, and a test says so. Code copied into a package
    /// under a licence of its own does too, which no test can see: look for other people's
    /// copyright lines in the package's source.
    static let all = [
        Credit(name: SomewhereFonts.sansFamily, summary: String(localized: "The font for text and controls"), licence: "Open Font License", file: "Inter-OFL", folder: "Fonts"),
        Credit(name: SomewhereFonts.displayFamily, summary: String(localized: "The font for titles"), licence: "Open Font License", file: "ZenOldMincho-OFL", folder: "Fonts"),
        Credit(name: "MingCute", summary: String(localized: "The icons on buttons and menus"), licence: "Apache 2.0", file: "MingCute"),
        Credit(name: "KeyboardShortcuts", summary: String(localized: "Shortcuts that work in any app"), licence: "MIT", file: "KeyboardShortcuts", package: "keyboardshortcuts"),
        Credit(name: "GRDB", summary: String(localized: "Keeps the index that makes search fast"), licence: "MIT", file: "GRDB", package: "grdb.swift"),
        Credit(name: "Active Support", summary: String(localized: "Used inside GRDB"), licence: "MIT", file: "ActiveSupport"),
        Credit(name: "Swift", summary: String(localized: "Used inside GRDB"), licence: "Apache 2.0", file: "Swift"),
    ]
}

/// What Somewhere is built with. Each row opens its licence underneath.
struct CreditsSettings: View {
    @State private var opened: Set<Credit.ID> = []

    var body: some View {
        SettingsCard {
            ForEach(Credit.all) { credit in
                CreditRow(credit: credit, isOpen: opened.contains(credit.id)) {
                    opened.formSymmetricDifference([credit.id])
                }
            }
        }
    }
}

private struct CreditRow: View {
    let credit: Credit
    let isOpen: Bool
    let toggle: () -> Void

    @State private var isHovered = false

    var body: some View {
        VStack(spacing: .zero) {
            Button(action: toggle) {
                HStack(spacing: SomewhereSpacing.s4) {
                    SettingWords(title: credit.name, summary: credit.summary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    SettingNote(credit.licence)
                    SomewhereIcon(isOpen ? .downLine : .rightLine)
                        .foregroundStyle(SomewhereColor.textMuted)
                        .accessibilityHidden(true)
                }
                .padding(.vertical, SomewhereSpacing.s3)
                .padding(.horizontal, SettingsMetrics.rowPadding)
                .frame(minHeight: SettingsMetrics.rowHeight)
                .background(isHovered ? SomewhereColor.surface : .clear)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { isHovered = $0 }
            .accessibilityValue(isOpen ? Text("Licence shown") : Text("Licence hidden"))
            if isOpen, let text = credit.text {
                Text(text)
                    .somewhereText(.key)
                    .foregroundStyle(SomewhereColor.text)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(SomewhereSpacing.s4)
                    .background(SomewhereColor.surface, in: RoundedRectangle(cornerRadius: SomewhereRadius.md, style: .continuous))
                    .padding([.horizontal, .bottom], SettingsMetrics.rowPadding)
            }
        }
        .settingsRowDivider()
    }
}
