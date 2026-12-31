import SwiftUI

// Model (#26), Suggest a Space (#24) and the rest of Finding (#25) each get their rows when they are built.

extension Setting {
    static let titlesAndTags = Setting(
        id: "titlesAndTags", page: .ai, title: String(localized: "Write titles and tags"),
        summary: String(localized: "Name and tag saves that have none, on this Mac"),
        keywords: String(localized: "automatic name label organise")
    )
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

    /// Left out on a Mac that can't run it, where there is nothing to turn on.
    static let organising = OnDeviceAI.status == .unsupported ? [] : [titlesAndTags]
    static let ai = organising + [textInScreenshots, mcpServer, setupPrompt, setupText]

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
    @AppStorage(TitlesAndTags.settingKey) private var writesTitles = true

    var body: some View {
        if !Setting.organising.isEmpty {
            SettingsSection(String(localized: "Organising")) {
                SettingRow(.titlesAndTags, summary: writesTitles ? waiting : nil, fix: writesTitles ? turnOn : nil) {
                    SomewhereSwitch(Setting.titlesAndTags.title, isOn: $writesTitles)
                }
            }
        }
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

    /// Follows the model, which can be observed.
    private var waiting: String? {
        switch OnDeviceAI.status {
        case .turnedOff: String(localized: "Turn on Apple Intelligence in System Settings to use this")
        case .gettingReady: String(localized: "Starts once Apple Intelligence is ready on this Mac")
        case .ready, .unsupported: nil
        }
    }

    private var turnOn: SettingRow<SomewhereSwitch>.Fix? {
        waiting == nil ? nil : .init(title: String(localized: "Open System Settings")) { NSWorkspace.shared.open(OnDeviceAI.settingsURL) }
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
