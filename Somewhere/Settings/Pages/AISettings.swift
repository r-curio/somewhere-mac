import SwiftUI

extension Setting {
    static let searchByMeaning = Setting(
        id: "searchByMeaning", page: .ai, title: String(localized: "Search by meaning"),
        summary: String(localized: "Find saves about what you type, and pictures that show it"),
        keywords: String(localized: "semantic related AI find")
    )
    static let similarSaves = Setting(
        id: "similarSaves", page: .ai, title: String(localized: "Similar saves"),
        summary: String(localized: "Show saves like the selected one beside it"),
        keywords: String(localized: "related alike look inspector")
    )
    static let titlesAndTags = Setting(
        id: "titlesAndTags", page: .ai, title: String(localized: "Write titles and tags"),
        summary: String(localized: "Name and tag each new save, without changing what you wrote"),
        keywords: String(localized: "organise automatic name label")
    )
    static let summaries = Setting(
        id: "summaries", page: .ai, title: String(localized: "Write summaries"),
        summary: String(localized: "Say in a sentence or two what links, PDFs, posts and long texts are about"),
        keywords: String(localized: "summarise automatic description")
    )
    static let suggestSpaces = Setting(
        id: "suggestSpaces", page: .ai, title: String(localized: "Suggest a Space"),
        summary: String(localized: "Show where a save in Unsorted could go, from what you filed before"),
        keywords: String(localized: "organise sort file unsorted suggestion")
    )
    static let sortAutomatically = Setting(
        id: "sortAutomatically", page: .ai, title: String(localized: "Sort automatically"),
        summary: String(localized: "File new saves when AI is very sure of the Space, and leave the rest in Unsorted"),
        keywords: String(localized: "organise file unsorted by itself auto")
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

    static let ai = [ownAI, searchByMeaning, similarSaves, textInScreenshots, titlesAndTags, summaries, suggestSpaces, sortAutomatically, mcpServer, setupPrompt, setupText]

    /// The same setting, greyed out while something else has to be turned on first.
    func available(_ isAvailable: Bool) -> Setting {
        var setting = self
        setting.isAvailable = isAvailable
        return setting
    }
}

struct AISettings: View {
    private let connection = AIConnection.shared
    private let reading = ReadingProgress.shared
    /// The read-only MCP server, off until turned on here.
    @AppStorage(MCPSetting.key) private var isServerOn = false
    @AppStorage(TextBackfill.settingKey) private var readsText = true
    @AppStorage(WordMeaning.settingKey) private var searchesByMeaning = true
    @AppStorage(SimilarSaves.settingKey) private var showsSimilar = true
    @AppStorage(TitlesAndTags.settingKey) private var writesTitles = true
    @AppStorage(Summaries.settingKey) private var writesSummaries = true
    @AppStorage(SpaceSuggestions.settingKey) private var suggestsSpaces = true
    @AppStorage(AutomaticSorting.settingKey) private var sortsSince = 0.0

    private var sortsAutomatically: Binding<Bool> {
        Binding { sortsSince > 0 } set: { sortsSince = $0 ? Date.now.timeIntervalSinceReferenceDate : 0 }
    }

    /// What it can find grows while it is reading.
    private var readingSummary: String? {
        guard searchesByMeaning, let left = reading.left else { return nil }
        return String(localized: "Reading your library: \(left.total - left.count) of \(left.total) saves done")
    }

    var body: some View {
        ModelSection(connection: connection)
        SettingsSection(String(localized: "Finding")) {
            SettingRow(.searchByMeaning, summary: readingSummary) { SomewhereSwitch(Setting.searchByMeaning.title, isOn: $searchesByMeaning) }
            SettingRow(.similarSaves) { SomewhereSwitch(Setting.similarSaves.title, isOn: $showsSimilar) }
            SettingRow(.textInScreenshots) { SomewhereSwitch(Setting.textInScreenshots.title, isOn: $readsText) }
        }
        SettingsSection(String(localized: "Organising")) {
            SettingRow(.titlesAndTags.available(connection.model != nil)) { SomewhereSwitch(Setting.titlesAndTags.title, isOn: $writesTitles) }
            SettingRow(.summaries.available(connection.model != nil)) { SomewhereSwitch(Setting.summaries.title, isOn: $writesSummaries) }
            SettingRow(.suggestSpaces) { SomewhereSwitch(Setting.suggestSpaces.title, isOn: $suggestsSpaces) }
            // It files what is suggested, so it goes off with the suggestions.
            SettingRow(.sortAutomatically.available(suggestsSpaces)) { SomewhereSwitch(Setting.sortAutomatically.title, isOn: sortsAutomatically) }
                .onChange(of: suggestsSpaces) { if !suggestsSpaces { sortsSince = 0 } }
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
