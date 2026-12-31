import SwiftUI

/// One setting: its name and a line about it on the left, its control on the right.
///
/// A setting that isn't available is greyed out as a whole. Its control can't be reached with
/// the pointer or the keyboard, and VoiceOver reads the row as unavailable.
struct SettingRow<Control: View>: View {
    let setting: Setting
    /// Says what is going on now, in place of the usual line.
    var summary: String?
    /// Opens the place that fixes what `summary` says.
    var fix: Fix?
    @ViewBuilder var control: Control

    struct Fix {
        let title: String
        let action: () -> Void

        static func inSystemSettings(_ open: @escaping () -> Void) -> Fix {
            Fix(title: String(localized: "Open System Settings"), action: open)
        }
    }

    init(_ setting: Setting, summary: String? = nil, fix: Fix? = nil, @ViewBuilder control: () -> Control) {
        self.setting = setting
        self.summary = summary
        self.fix = fix
        self.control = control()
    }

    var body: some View {
        content
            .padding(.vertical, SomewhereSpacing.s3)
            .padding(.horizontal, SettingsMetrics.rowPadding)
            .frame(minHeight: SettingsMetrics.rowHeight)
            .animatesLayout(with: summary)
            .settingsRowDivider()
            .id(setting.id)
    }

    @ViewBuilder private var content: some View {
        if setting.isAvailable {
            HStack(spacing: SomewhereSpacing.s4) {
                // In a small window the button goes under the text, which needs the width. The
                // control stays out of this, or it would lose its state when the layout changes.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: SomewhereSpacing.s4) {
                        words.fixedSize()
                        Spacer(minLength: .zero)
                        fixButton
                    }
                    VStack(alignment: .leading, spacing: SomewhereSpacing.s2) {
                        words
                        fixButton
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                control
            }
            .transition(.somewhereFade)
        } else {
            HStack(spacing: SomewhereSpacing.s4) {
                words.frame(maxWidth: .infinity, alignment: .leading)
                control
            }
            .environment(\.fadesWhenDisabled, false)
            // Faded as one picture, or a switch's knob would let its track show through.
            .compositingGroup()
            .opacity(SomewhereOpacity.unavailable)
            .accessibilityElement(children: .ignore)
            // In the label, because VoiceOver doesn't say that plain text is dimmed.
            .accessibilityLabel("\(setting.title), unavailable, \(setting.summary)")
            .accessibilityAddTraits(.isStaticText)
            .disabled(true)
            .transition(.somewhereFade)
        }
    }

    private var words: some View { SettingWords(title: setting.title, summary: summary ?? setting.summary) }

    @ViewBuilder private var fixButton: some View {
        if let fix {
            Button(fix.title, action: fix.action).buttonStyle(.somewhere()).transition(.somewhereFade)
        }
    }
}

/// The name of a setting over its grey line.
struct SettingWords: View {
    let title: String
    let summary: String

    var body: some View {
        VStack(alignment: .leading, spacing: SomewhereSpacing.s1 / 2) {
            Text(title)
                .somewhereText(.sm.weight(.medium))
                .foregroundStyle(SomewhereColor.text)
                .frame(minHeight: SomewhereLeading.sm)
            Text(summary)
                .somewhereText(.key)
                .foregroundStyle(SomewhereColor.textMuted)
                .frame(minHeight: SomewhereLeading.sm)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A word or two in place of a control, such as a version number.
struct SettingNote: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .somewhereText(.sm)
            .foregroundStyle(SomewhereColor.textMuted)
            .fixedSize()
    }
}
