import AppKit
import ImageIO
import OSLog
import UniformTypeIdentifiers
import UserNotifications

/// What a save confirmation says.
enum SaveNote: Equatable, Sendable {
    /// Something was saved, and where.
    case saved(SavedPlace)
    /// It was in the library before, so nothing new was saved.
    case alreadySaved
    /// Something wasn't saved, and why, such as “Somewhere can’t save “Report.pdf””.
    case problem(String)
    /// macOS keeps Somewhere from asking this browser for its page.
    case automationOff(browser: String)

    var title: String {
        switch self {
        case .saved(.inbox): String(localized: "Saved to Unsorted")
        case .saved(.space(let name)): String(localized: "Saved to \(name)")
        // The same words as the Chrome extension's save card.
        case .alreadySaved: String(localized: "Already in Somewhere")
        case .problem(let message): message
        case .automationOff(let browser): String(localized: "Turn on \(browser) in Automation to save its pages")
        }
    }

    /// The System Settings page a click opens, when that is where the fix is. Otherwise a click opens the library.
    var settingsURL: URL? {
        switch self {
        case .automationOff: URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")
        default: nil
        }
    }
}

/// Posts save confirmations and errors as macOS notifications.
///
/// Somewhere asks for notification permission the first time it has something to confirm.
/// "Notify when something is saved" in Settings turns the confirmations off. Problems are
/// still shown, because a save that failed would otherwise go unnoticed.
/// When notifications are off for Somewhere in macOS, nothing is shown; the saved item still appears in
/// the library. Clicking a notification opens the library, or System Settings when the fix is there.
@MainActor
final class SaveNotifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = SaveNotifier()

    /// Groups Somewhere's confirmations into one stack in Notification Center.
    static let threadIdentifier = "com.rcurio.Nen.saves"

    nonisolated static let settingsURLKey = "settingsURL"

    private static let logger = Logger(subsystem: "com.rcurio.Nen", category: "Notifications")

    /// The "Notify when something is saved" switch. On until it is turned off.
    nonisolated static let settingKey = "NotifyWhenSaved"

    static func shouldPost(_ note: SaveNote, defaults: UserDefaults = .standard) -> Bool {
        switch note {
        case .saved, .alreadySaved: defaults.object(forKey: settingKey) as? Bool ?? true
        case .problem, .automationOff: true
        }
    }

    private var center: UNUserNotificationCenter { .current() }

    /// Becomes the notification delegate, so banners also show while Somewhere is in front and
    /// clicks open the library. Call when the app finishes launching.
    func install() {
        center.delegate = self
    }

    /// True inside the test runner, which hosts the tests in the real app. Tests must never
    /// post or ask for permission: macOS asks only once, and a test run would use that up.
    nonisolated static let isRunningTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        || ProcessInfo.processInfo.environment["XCTestSessionIdentifier"] != nil
        || NSClassFromString("XCTestCase") != nil

    /// Posts `note`, with `thumbnail` attached when there is one.
    func post(_ note: SaveNote, thumbnail: CGImage? = nil) {
        guard !Self.isRunningTests, Self.shouldPost(note) else { return }
        // Encode now, while the image is in hand; the notification store takes the file over.
        let attachmentURL = thumbnail.flatMap(Self.writeAttachment)
        Task {
            guard await isAllowed() else {
                if let attachmentURL { try? FileManager.default.removeItem(at: attachmentURL) }
                Self.logger.notice("Notifications are off for Somewhere; skipped a save confirmation")
                return
            }
            do {
                try await center.add(Self.request(for: note, attachmentURL: attachmentURL))
            } catch {
                if let attachmentURL { try? FileManager.default.removeItem(at: attachmentURL) }
                Self.logger.error("Could not post a notification: \(error)")
            }
        }
    }

    /// The notification for `note`. Title only: the confirmation explains itself.
    static func request(for note: SaveNote, attachmentURL: URL?) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = note.title
        content.threadIdentifier = threadIdentifier
        if let settingsURL = note.settingsURL { content.userInfo = [settingsURLKey: settingsURL.absoluteString] }
        if let attachmentURL,
           let attachment = try? UNNotificationAttachment(identifier: "thumbnail", url: attachmentURL) {
            content.attachments = [attachment]
        }
        return UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
    }

    private static func canShow(_ settings: UNNotificationSettings) -> Bool {
        settings.alertSetting == .enabled || settings.notificationCenterSetting == .enabled
    }

    /// True when System Settings keeps Somewhere's notifications from showing anywhere.
    func isBlocked() async -> Bool {
        #if DEBUG
        // `-SomewhereNotificationsBlocked YES` shows the state without changing the Mac's settings.
        if UserDefaults.standard.bool(forKey: "SomewhereNotificationsBlocked") { return true }
        #endif
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .denied: return true
        // Somewhere hasn't asked yet, which it does at the first save.
        case .notDetermined: return false
        default: return !Self.canShow(settings)
        }
    }

    static func openSystemSettings() {
        let id = Bundle.main.bundleIdentifier ?? ""
        guard let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(id)") else { return }
        NSWorkspace.shared.open(url)
    }

    private func isAllowed() async -> Bool {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional:
            return Self.canShow(settings)
        case .notDetermined:
            do {
                return try await center.requestAuthorization(options: [.alert])
            } catch {
                Self.logger.error("Could not ask for notification permission: \(error)")
                return false
            }
        default:
            return false
        }
    }

    /// Writes `image` as a PNG in a temporary folder, for a notification attachment.
    private static func writeAttachment(_ image: CGImage) -> URL? {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "Somewhere-notification-\(UUID().uuidString).png", directoryHint: .notDirectory)
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination) ? url : nil
    }

    // MARK: - UNUserNotificationCenterDelegate

    /// Somewhere is often the app in front when it saves (a paste into the library window), and
    /// macOS hides banners from the frontmost app unless asked.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let settings = response.notification.request.content.userInfo[Self.settingsURLKey] as? String
        await MainActor.run {
            if let url = settings.flatMap(URL.init(string:)) {
                NSWorkspace.shared.open(url)
                return
            }
            AppActions.shared.perform(.openLibrary)
        }
    }
}
