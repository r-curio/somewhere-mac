import SwiftUI

extension Setting {
    static let ownAI = Setting(
        id: "ownAI", page: .ai, title: String(localized: "Write with"),
        summary: String(localized: "Choose one to write titles, tags and summaries, everything else runs on this Mac"),
        keywords: String(localized: "model provider API key") + " " + AIProvider.allCases.map(\.name).joined(separator: " ")
    )
    // These two come and go with the one above, so search finds that instead.
    fileprivate static let ownAIKey = Setting(
        id: "ownAIKey", page: .ai, title: String(localized: "Key"), summary: String(localized: "Paste it and press Return, it is kept in your Keychain")
    )
    fileprivate static let ownAIModel = Setting(
        id: "ownAIModel", page: .ai, title: String(localized: "Model"), summary: String(localized: "A small, fast one is enough")
    )
}

/// Which AI writes: its provider, then the key it needs, then the model.
struct ModelSection: View {
    let connection: AIConnection

    var body: some View {
        SettingsSection(String(localized: "Model")) {
            SettingRow(
                .ownAI, summary: problem(in: .provider) ?? privacy,
                fix: connection.problem == .turnedOff
                    ? .init(title: String(localized: "Open System Settings")) { NSWorkspace.shared.open(OnDeviceAI.settingsURL) } : nil
            ) {
                SomewhereValueMenu(
                    name: Setting.ownAI.title,
                    choices: [.init(value: nil, name: String(localized: "None"))] + providers.map { .init(value: $0, name: $0.name) },
                    selection: Binding { connection.provider } set: { connection.choose($0) }, placeholder: ""
                )
            }
            if connection.provider?.needsKey == true {
                SettingRow(.ownAIKey, summary: problem(in: .key) ?? (connection.hasKey ? String(localized: "Kept in your Keychain") : nil)) {
                    KeyControl(connection: connection)
                }
                // Another provider has another key, so nothing typed is left behind.
                .id(connection.provider)
                .transition(.somewhereRise(from: .top))
            }
            if hasModels {
                SettingRow(.ownAIModel, summary: problem(in: .model)) {
                    SomewhereValueMenu(
                        name: Setting.ownAIModel.title, choices: connection.models.map { .init(value: $0.id, name: $0.name) },
                        selection: Binding { connection.model } set: { $0.map(connection.choose(model:)) },
                        placeholder: connection.model ?? String(localized: "Choose")
                    )
                    .shakes(with: connection.refusals)
                }
                .transition(.somewhereRise(from: .top))
            }
        }
        .animatesLayout(with: [connection.provider?.name, hasModels.description])
        .task { connection.refresh() }
    }

    /// Without Apple's on a Mac that can't run it.
    private var providers: [AIProvider] { OnDeviceAI.status == .unsupported ? AIProvider.services : AIProvider.allCases }

    /// Apple's has only one, so there is nothing to choose.
    private var hasModels: Bool { connection.provider != .apple && (connection.model != nil || !connection.models.isEmpty) }

    /// Before anything is chosen, the row's own line says it.
    private var privacy: String? {
        switch connection.provider {
        case nil: nil
        case .apple, .ollama: String(localized: "Runs on this Mac, so nothing leaves it")
        default: String(localized: "Gets the words of each new save, never its pictures")
        }
    }

    private enum Row { case provider, key, model }

    /// What is wrong or going on, in the row it is about.
    private func problem(in row: Row) -> String? {
        let needsKey = connection.provider?.needsKey == true
        let place: Row = switch connection.problem {
        case .badKey, .keychain: needsKey ? .key : .provider
        case nil: hasModels ? .model : needsKey && !connection.hasKey ? .key : .provider
        default: hasModels ? .model : .provider
        }
        guard row == place else { return nil }
        return switch connection.problem {
        case .badKey: String(localized: "This key doesn’t work")
        case .keychain: String(localized: "Your Keychain didn’t allow it")
        case .limit: String(localized: "Out of credit, or asked too often")
        case .unusableModel, .refused: String(localized: "This model can’t do it, try another")
        case .turnedOff: String(localized: "Turn on Apple Intelligence in System Settings")
        case .gettingReady: String(localized: "Getting ready, which can take a while")
        case .unreachable:
            switch connection.provider {
            case .apple: String(localized: "It didn’t answer, and is asked again later")
            case .ollama: String(localized: "Can’t reach it, check that it is running")
            default: String(localized: "Can’t reach it, check your connection")
            }
        case nil: connection.isChecking && connection.provider != nil ? String(localized: "Checking") : nil
        }
    }
}

/// Where the key is pasted, or the way to take it out again.
private struct KeyControl: View {
    let connection: AIConnection

    @State private var text = ""

    var body: some View {
        ZStack(alignment: .trailing) {
            if connection.hasKey {
                Button("Remove") {
                    text = ""
                    connection.removeKey()
                }
                .buttonStyle(.somewhere())
                .transition(.somewhereGrow(from: .trailing))
            } else {
                SomewhereTextField(String(localized: "Your key"), text: $text, isSecret: true)
                    .frame(width: SettingsMetrics.searchWidth)
                    .onSubmit { connection.submit(key: text) }
                    .shakes(with: connection.refusals)
                    .transition(.somewhereGrow(from: .trailing))
            }
        }
        .animation(.somewhereQuick, value: connection.hasKey)
    }
}
