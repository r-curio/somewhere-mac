import AppKit
import SwiftUI

struct SomewhereApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: SomewhereAppDelegate

    init() {
        #if DEBUG
        HotReload.start()
        #endif
        // Before anything reads a shortcut.
        if !SaveNotifier.isRunningTests { SomewhereShortcut.moveDefaults() }
        AppActions.shared.registerGlobalShortcuts()
        CapturePanel.register()
        ScreenCapture.register()
        PageCapture.register()
        QuoteCapture.register()
        SaveAnything.register()
        LibraryWindowController.registerHandler()
    }

    var body: some Scene {
        // The menu bar icon and its menu are AppKit (`StatusItemController`), so the icon
        // can take drops. SwiftUI still needs a scene; this one shows no window.
        Settings {
            EmptyView()
        }
        // ⌘, while Somewhere is in front with no library window, which would open the empty scene above.
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("Settings") { AppActions.shared.perform(.openSettings) }
                    .keyboardShortcut(",")
            }
        }
    }
}

final class SomewhereAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated {
            StatusItemController.shared.install()
            SaveNotifier.shared.install()
            // Chrome starts Somewhere without this launch's settings, so a debug build showing another
            // library doesn't connect itself. A copy connected earlier still saves to the real one.
            if !SaveNotifier.isRunningTests, LibraryStore.isShowingDefault() {
                BrowserConnection.register()
            }
            guard !SaveNotifier.isRunningTests else { return }
            QuoteCapture.shared.installService()
            // Opening Somewhere shows the library. Starting at login stays quiet in the menu bar.
            guard !Self.launchedAsLoginItem else { return }
            guard notification.userInfo?[NSApplication.launchIsDefaultUserInfoKey] as? Bool == false else {
                AppActions.shared.perform(.openLibrary)
                return
            }
            // Perhaps opened by the Services menu, to save a quote for someone busy in another app. Its
            // words follow at once, but a Mac that has just started can be slow.
            Task {
                try? await Task.sleep(for: .seconds(2))
                if !QuoteCapture.shared.hasServedRequest { AppActions.shared.perform(.openLibrary) }
            }
        }
    }

    /// Clicking the Dock icon with the library closed opens it again.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            MainActor.assumeIsolated { AppActions.shared.perform(.openLibrary) }
        }
        return true
    }

    /// Whether macOS started Somewhere because it's set to open at login.
    private static var launchedAsLoginItem: Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent,
              event.eventID == AEEventID(kAEOpenApplication) else { return false }
        return event.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue
            == OSType(keyAELaunchedAsLogInItem)
    }

    /// Quitting waits for edits that are shown in the library but not yet on disk.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        MainActor.assumeIsolated {
            guard let edits = LibraryWindowController.shared.finishEditing() else { return .terminateNow }
            Task {
                await edits.value
                sender.reply(toApplicationShouldTerminate: true)
            }
            return .terminateLater
        }
    }
}
