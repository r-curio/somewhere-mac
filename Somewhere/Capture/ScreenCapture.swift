import AppKit
import OSLog
@preconcurrency import ScreenCaptureKit

/// Screen-region screenshots (#8): the screenshot shortcut shows the region overlay,
/// captures the region with ScreenCaptureKit and saves it to the Inbox.
@MainActor
final class ScreenCapture {
    static let shared = ScreenCapture()

    private static let logger = Logger(subsystem: "com.rcurio.Nen", category: "ScreenCapture")

    private let overlay = RegionSelectionOverlay()
    private var isCapturing = false

    /// Plugs the screenshot action into the menu item and global shortcut.
    static func register() {
        AppActions.shared.setHandler(for: .takeScreenshot) {
            shared.takeScreenshot()
        }
    }

    func takeScreenshot() {
        guard !isCapturing else {
            Self.logger.notice("Screenshot ignored: a capture is already in progress")
            return
        }

        // Read before anything appears, so the source is the app the user was looking at.
        let frontmost = NSWorkspace.shared.frontmostApplication.map {
            FrontmostApp(name: $0.localizedName, bundleID: $0.bundleIdentifier)
        }

        let step = ScreenRecordingPermission.nextStep()
        Self.logger.notice("Screenshot requested; Screen Recording step: \(String(describing: step), privacy: .public)")
        switch step {
        case .capture:
            selectAndCapture(source: frontmost)
        case .askSystem:
            ScreenRecordingPermission.request()
        case .explainFix:
            // The preflight check can stay false until Somewhere relaunches, even after the user
            // turned the permission on, so ask ScreenCaptureKit before explaining anything.
            isCapturing = true
            Task {
                let canCapture = await ScreenRecordingPermission.canCaptureNow()
                Self.logger.notice("Screen Recording preflight was off; ScreenCaptureKit can capture: \(canCapture, privacy: .public)")
                isCapturing = false
                if canCapture {
                    selectAndCapture(source: frontmost)
                } else {
                    // Only Somewhere's panel here: asking macOS now could raise its own prompt
                    // underneath. The panel asks macOS when the user chooses to fix it.
                    CapturePanels.showScreenRecordingOff()
                }
            }
        }
    }

    private func selectAndCapture(source: FrontmostApp?) {
        guard !isCapturing else { return }
        isCapturing = true
        Task {
            defer { isCapturing = false }
            guard let region = await overlay.selectRegion() else {
                Self.logger.notice("Screenshot cancelled: no region selected")
                return
            }
            await captureAndSave(region, source: source)
        }
    }

    private func captureAndSave(_ region: CaptureRegion, source: FrontmostApp?) async {
        let image: CGImage
        do {
            // Give the overlay a frame to leave the screen. It is also excluded from the capture.
            try? await Task.sleep(for: .milliseconds(50))
            image = try await RegionCapturer.capture(region)
        } catch {
            if ScreenRecordingPermission.isDenial(error) {
                // Revoked, or macOS asked again and the user didn't allow it.
                CapturePanels.showScreenRecordingOff()
            } else {
                Self.logger.error("Capture failed: \(error)")
                CapturePanels.showFailed()
            }
            return
        }

        let item = Screenshot.makeItem(source: source, ownBundleID: Bundle.main.bundleIdentifier)
        do {
            try await Self.save(image, scale: region.display.scale, as: item)
            CapturePanels.showSaved(thumbnail: image)
        } catch {
            Self.logger.error("Could not save screenshot: \(error)")
            CapturePanels.showFailed()
        }
    }

    nonisolated private static func save(_ image: CGImage, scale: CGFloat, as item: Item) async throws {
        let store = try LibraryStore(rootURL: LibraryStore.currentRootURL())
        let temporary = FileManager.default.temporaryDirectory
            .appending(path: "Somewhere-\(item.id.uuidString).png", directoryHint: .notDirectory)
        defer { try? FileManager.default.removeItem(at: temporary) }
        try Screenshot.writePNG(image, scale: scale, to: temporary)
        try await store.create(item, original: temporary)
    }
}

/// Captures one region of one display with ScreenCaptureKit.
enum RegionCapturer {
    static func capture(_ region: CaptureRegion) async throws -> CGImage {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == region.display.id }) else {
            throw ScreenshotError.displayNotFound
        }
        // Leave what Somewhere floats over the screen (the overlay, a panel) out of the picture. The library
        // window stays in, or a part picked out of it would show what is behind.
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let somewhere = content.applications.filter { $0.processID == ownPID }
        let library = content.windows.filter { $0.owningApplication?.processID == ownPID && $0.windowLayer == 0 }
        let filter = SCContentFilter(display: display, excludingApplications: somewhere, exceptingWindows: library)

        let configuration = SCStreamConfiguration()
        configuration.sourceRect = region.displayRect
        let pixels = region.pixelSize
        configuration.width = pixels.width
        configuration.height = pixels.height
        configuration.showsCursor = false
        configuration.captureResolution = .best

        return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
    }
}

/// The Screen Recording permission, asked for at the moment of first capture.
enum ScreenRecordingPermission {
    private static let askedKey = "screenRecordingAsked"

    /// System Settings › Privacy & Security › Screen Recording.
    static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!

    static func nextStep(defaults: UserDefaults = .standard) -> PermissionStep {
        PermissionStep.next(
            hasAccess: CGPreflightScreenCaptureAccess(),
            hasAskedBefore: defaults.bool(forKey: askedKey)
        )
    }

    /// Shows the macOS prompt the first time, which offers to open System Settings. Once the
    /// user has answered it shows nothing, but it still adds Somewhere to the Screen Recording list
    /// if that list was reset. The next press captures if allowed, or explains the fix if not.
    static func request(defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: askedKey)
        _ = CGRequestScreenCaptureAccess()
    }

    /// Whether ScreenCaptureKit will capture right now, whatever the preflight check says.
    static func canCaptureNow() async -> Bool {
        do {
            _ = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            return true
        } catch {
            return false
        }
    }

    /// Whether a capture error means the permission is off, rather than something else going wrong.
    static func isDenial(_ error: Error) -> Bool {
        if let error = error as? SCStreamError, error.code == .userDeclined { return true }
        let nsError = error as NSError
        return nsError.domain == SCStreamErrorDomain && nsError.code == SCStreamError.Code.userDeclined.rawValue
    }
}
