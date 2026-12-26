import AppKit
import SwiftUI

extension Setting {
    static let openAtLogin = Setting(
        id: "openAtLogin", page: .general, title: String(localized: "Open at login"),
        summary: String(localized: "Start Somewhere when you log in to your Mac"), keywords: String(localized: "launch startup automatically")
    )
    static let notifyWhenSaved = Setting(
        id: "notifyWhenSaved", page: .general, title: String(localized: "Notify when something is saved"),
        summary: String(localized: "Show a notification after each save"), keywords: String(localized: "notifications alerts banner")
    )
    static let saveAnything = Setting(
        id: "saveAnything", page: .general, title: String(localized: "Save anything"),
        summary: String(localized: "Save the text you have selected, the page in your browser or a new capture"), keywords: shortcutWords
    )
    static let newCapture = Setting(
        id: "newCapture", page: .general, title: String(localized: "New capture"),
        summary: String(localized: "Open the capture panel from any app"), keywords: shortcutWords
    )
    static let takeScreenshot = Setting(
        id: "takeScreenshot", page: .general, title: String(localized: "Take screenshot"),
        summary: String(localized: "Save any part of your screen"), keywords: shortcutWords
    )
    static let savePage = Setting(
        id: "savePage", page: .general, title: String(localized: "Save page"),
        summary: String(localized: "Save the page open in your browser"), keywords: shortcutWords + " " + String(localized: "link website")
    )
    static let saveQuote = Setting(
        id: "saveQuote", page: .general, title: String(localized: "Save quote"),
        summary: String(localized: "Save the text you have selected"), keywords: shortcutWords
    )
    static let importSaves = Setting(
        id: "import", page: .general, title: String(localized: "Import"),
        summary: String(localized: "Bring in saves from other apps"), isAvailable: false
    )
    static let dailyView = Setting(
        id: "dailyView", page: .general, title: String(localized: "Daily view"),
        summary: String(localized: "See a few old saves again each day"), isAvailable: false
    )
    static let largestVideo = Setting(
        id: "largestVideo", page: .general, title: String(localized: "Largest video size"),
        summary: String(localized: "Skip videos bigger than this"), isAvailable: false
    )
    static let appLanguage = Setting(
        id: "appLanguage", page: .general, title: String(localized: "App language"),
        summary: String(localized: "Choose the language for menus and controls"), isAvailable: false
    )

    static let general = [
        openAtLogin, notifyWhenSaved, saveAnything, takeScreenshot, newCapture, savePage, saveQuote,
        importSaves, dailyView, largestVideo, appLanguage,
    ]

    private static let shortcutWords = String(localized: "shortcuts keyboard hotkey")
}

extension SomewhereShortcut {
    /// Its row in Settings.
    var setting: Setting {
        switch self {
        case .saveAnything: .saveAnything
        case .capturePanel: .newCapture
        case .screenshot: .takeScreenshot
        case .savePage: .savePage
        case .saveQuote: .saveQuote
        }
    }
}

struct GeneralSettings: View {
    let recorder: ShortcutRecorder

    @AppStorage(SaveNotifier.settingKey) private var notifies = true
    @State private var loginItem = LoginItem()
    @State private var areNotificationsBlocked = false
    @State private var canReadSelection = true

    var body: some View {
        Group {
            SettingsSection(String(localized: "App")) {
                SettingRow(
                    .openAtLogin,
                    summary: loginItem.needsApproval ? String(localized: "Allow Somewhere in System Settings to finish") : nil,
                    fix: loginItem.needsApproval ? .init(title: openSystemSettings) { LoginItem.openSystemSettings() } : nil
                ) {
                    SomewhereSwitch(Setting.openAtLogin.title, isOn: Binding { loginItem.isOn } set: { loginItem.set($0) })
                }
                SettingRow(
                    .notifyWhenSaved,
                    summary: isBlocked ? String(localized: "Notifications from Somewhere are off in System Settings") : nil,
                    fix: isBlocked ? .init(title: openSystemSettings) { SaveNotifier.openSystemSettings() } : nil
                ) {
                    SomewhereSwitch(Setting.notifyWhenSaved.title, isOn: $notifies)
                }
            }
            SettingsSection(String(localized: "Shortcuts")) {
                ForEach(SomewhereShortcut.allCases, id: \.self) { shortcut in
                    let needsPermission = shortcut == .saveAnything && !canReadSelection
                    SettingRow(
                        shortcut.setting,
                        summary: needsPermission
                            ? String(localized: "Turn on Somewhere in \(AccessibilityPermission.pageName) to include selected text") : nil,
                        fix: needsPermission ? .init(title: openSystemSettings) { AccessibilityPermission.openSystemSettings() } : nil
                    ) {
                        ShortcutControl(shortcut: shortcut, recorder: recorder)
                    }
                }
            }
            SettingsSection(String(localized: "Library")) {
                SettingRow(.importSaves) { Button("Import") {}.buttonStyle(.somewhere()) }
                SettingRow(.dailyView) { SomewhereSwitch(Setting.dailyView.title, isOn: .constant(false)) }
                SettingRow(.largestVideo) { SomewhereMenuValue(String(localized: "500 MB")) }
            }
            SettingsSection(String(localized: "Language")) {
                SettingRow(.appLanguage) { SomewhereMenuValue(String(localized: "Same as Mac")) }
            }
        }
        .task { await refresh() }
        // Coming back from System Settings, where both can be changed.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await refresh() }
        }
        .alert("Couldn’t change Open at login", isPresented: $loginItem.couldNotChange) {}
    }

    private var openSystemSettings: String { String(localized: "Open System Settings") }
    private var isBlocked: Bool { notifies && areNotificationsBlocked }

    private func refresh() async {
        loginItem.refresh()
        canReadSelection = AccessibilityPermission.isOn
        areNotificationsBlocked = await SaveNotifier.shared.isBlocked()
    }
}
