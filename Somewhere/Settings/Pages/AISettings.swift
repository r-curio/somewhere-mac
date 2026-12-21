import SwiftUI

// Greyed out until they are built: Model is #26, Organising and Finding are #22 to #25.

extension Setting {
    static let onThisMac = Setting(
        id: "onThisMac", page: .ai, title: String(localized: "On this Mac"),
        summary: String(localized: "Private, free and works offline"), keywords: modelWords, isAvailable: false
    )
    static let withMyOwnKey = Setting(
        id: "withMyOwnKey", page: .ai, title: String(localized: "With my own key"),
        summary: String(localized: "Use the AI provider you already pay for"), keywords: modelWords, isAvailable: false
    )
    static let writeTitles = Setting(
        id: "writeTitles", page: .ai, title: String(localized: "Write titles and tags"),
        summary: String(localized: "Name and tag each new save"), isAvailable: false
    )
    static let suggestSpace = Setting(
        id: "suggestSpace", page: .ai, title: String(localized: "Suggest a Space"),
        summary: String(localized: "Offer a place for each new save"), isAvailable: false
    )
    static let similarSaves = Setting(
        id: "similarSaves", page: .ai, title: String(localized: "Similar saves"),
        summary: String(localized: "Show saves that look alike"), isAvailable: false
    )
    static let searchByMeaning = Setting(
        id: "searchByMeaning", page: .ai, title: String(localized: "Search by meaning"),
        summary: String(localized: "Find saves without the exact words"), isAvailable: false
    )
    static let textInScreenshots = Setting(
        id: "textInScreenshots", page: .ai, title: String(localized: "Text in screenshots"),
        summary: String(localized: "Find words inside your screenshots"), keywords: String(localized: "OCR"), isAvailable: false
    )
    static let mcpServer = Setting(
        id: "mcpServer", page: .ai, title: String(localized: "MCP server"),
        summary: String(localized: "Let your other AI apps search and read your library"),
        keywords: String(localized: "connect setup configuration Claude ChatGPT")
    )

    static let setupPrompt = Setting(
        id: "setupPrompt", page: .ai, title: String(localized: "Setup prompt"),
        summary: String(localized: "Paste this into your AI app and it sets up the connection"),
        keywords: String(localized: "copy connect")
    )
    static let setupText = Setting(
        id: "setupText", page: .ai, title: String(localized: "Setup text"),
        summary: String(localized: "For AI apps you set up by hand"),
        keywords: String(localized: "copy connect configuration JSON")
    )

    static let ai = [
        onThisMac, withMyOwnKey, writeTitles, suggestSpace, similarSaves, searchByMeaning, textInScreenshots,
        mcpServer, setupPrompt, setupText,
    ]

    private static let modelWords = String(localized: "model provider API")

    /// The same setting, greyed out while something else has to be turned on first.
    func available(_ isAvailable: Bool) -> Setting {
        var setting = self
        setting.isAvailable = isAvailable
        return setting
    }
}

struct AISettings: View {
    /// The read-only MCP server, off until turned on here.
    @AppStorage(MCPSetting.key) private var isServerOn = false

    var body: some View {
        SettingsSection(String(localized: "Model")) {
            ModelRow(setting: .onThisMac, isChosen: true)
            ModelRow(setting: .withMyOwnKey, isChosen: false)
        }
        SettingsSection(String(localized: "Organising")) {
            later(.writeTitles)
            later(.suggestSpace)
        }
        SettingsSection(String(localized: "Finding")) {
            later(.similarSaves)
            later(.searchByMeaning)
            later(.textInScreenshots)
        }
        SettingsSection(String(localized: "Connect your AI")) {
            SettingRow(.mcpServer) { SomewhereSwitch(Setting.mcpServer.title, isOn: $isServerOn) }
            // The server refuses to start while it is off, so there is nothing to set up yet.
            SettingRow(.setupPrompt.available(isServerOn)) {
                Button("Copy prompt") { MCPSetting.copy(MCPSetting.prompt) }.buttonStyle(.somewhere(.primary))
            }
            if isServerOn {
                PromptBox(prompt: MCPSetting.prompt)
                    .padding([.horizontal, .bottom], SettingsMetrics.rowPadding)
            }
            SettingRow(.setupText.available(isServerOn)) {
                Button("Copy text") { MCPSetting.copy(MCPSetting.configuration) }.buttonStyle(.somewhere())
            }
        }
    }

    private func later(_ setting: Setting) -> some View {
        SettingRow(setting) { SomewhereSwitch(setting.title, isOn: .constant(true)) }
    }
}

/// One of the two places the AI can run. Nothing to choose until #26, so it is always greyed out.
private struct ModelRow: View {
    let setting: Setting
    let isChosen: Bool

    @Environment(\.somewhereTheme) private var theme

    var body: some View {
        HStack(spacing: SomewhereSpacing.s4) {
            Circle()
                .strokeBorder(
                    isChosen ? theme.fill.color : SomewhereColor.borderStrong,
                    lineWidth: isChosen ? SomewhereSpacing.s1 * 1.5 : SomewhereStroke.hairline
                )
                .frame(width: SomewhereIconSize.regular, height: SomewhereIconSize.regular)
            SettingWords(title: setting.title, summary: setting.summary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .opacity(SomewhereOpacity.unavailable)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(setting.title), unavailable, \(setting.summary)")
        .accessibilityAddTraits(isChosen ? [.isStaticText, .isSelected] : .isStaticText)
        .disabled(true)
        .padding(.vertical, SomewhereSpacing.s3)
        .padding(.horizontal, SettingsMetrics.rowPadding)
        .frame(minHeight: SettingsMetrics.rowHeight)
        .settingsRowDivider()
        .id(setting.id)
    }
}

/// Shows what "Copy prompt" copies, spaced out so it is easier to read.
private struct PromptBox: View {
    let prompt: String

    var body: some View {
        VStack(alignment: .leading, spacing: .zero) {
            ForEach(Array(prompt.split(separator: "\n").enumerated()), id: \.offset) { index, line in
                let isIndented = line.hasPrefix(" ")
                Text(verbatim: line.trimmingCharacters(in: .whitespaces))
                    .somewhereText(.key)
                    .foregroundStyle(SomewhereColor.text)
                    .fixedSize(horizontal: false, vertical: true)
                    // Half the line spacing on each side, so lines are evenly apart when one wraps.
                    .padding(.vertical, SomewhereSpacing.s1 / 2)
                    .padding(.leading, isIndented ? SomewhereSpacing.s4 : .zero)
                    .padding(.top, index == 0 || isIndented ? .zero : SomewhereSpacing.s2 + SomewhereSpacing.s1 / 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(SettingsMetrics.rowPadding)
        .background(SomewhereColor.surface, in: RoundedRectangle(cornerRadius: SomewhereRadius.md, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
