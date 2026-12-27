import SwiftUI

// Model (#26), Organising (#23, #24) and the rest of Finding (#25) each get their rows when they are built.

extension Setting {
    static let textInScreenshots = Setting(
        id: "textInScreenshots", page: .ai, title: String(localized: "Text in screenshots"),
        summary: String(localized: "Read the words in new screenshots and pictures, so search finds them"),
        keywords: String(localized: "OCR recognise images")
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

    static let ai = [textInScreenshots, mcpServer, setupPrompt, setupText]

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
    @AppStorage(TextBackfill.settingKey) private var readsText = true

    var body: some View {
        SettingsSection(String(localized: "Finding")) {
            SettingRow(.textInScreenshots) { SomewhereSwitch(Setting.textInScreenshots.title, isOn: $readsText) }
        }
        SettingsSection(String(localized: "Connect your AI")) {
            SettingRow(.mcpServer) { SomewhereSwitch(Setting.mcpServer.title, isOn: $isServerOn) }
            // The server refuses to start while it is off, so there is nothing to set up yet.
            SettingRow(.setupPrompt.available(isServerOn)) {
                SomewhereCopyButton(title: String(localized: "Copy prompt"), prominence: .primary) { ItemPasteboard.copy(MCPSetting.prompt) }
            }
            if isServerOn {
                PromptBox(prompt: MCPSetting.prompt)
                    .padding([.horizontal, .bottom], SettingsMetrics.rowPadding)
                    .transition(.somewhereRise(from: .top))
            }
            SettingRow(.setupText.available(isServerOn)) {
                SomewhereCopyButton(title: String(localized: "Copy text")) { ItemPasteboard.copy(MCPSetting.configuration) }
            }
        }
        .animatesLayout(with: isServerOn)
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
