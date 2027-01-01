import Foundation

/// Whether the Mac has little power or cooling to spare, when work that can wait should.
enum PowerSaving {
    /// How long after it was saved someone may still be waiting for a save, so work on it goes on.
    static let stillNew: TimeInterval = 60 * 60
    /// Posted when `isOn` may have changed.
    static let changes = [Notification.Name.NSProcessInfoPowerStateDidChange, ProcessInfo.thermalStateDidChangeNotification]

    static var isOn: Bool {
        let process = ProcessInfo.processInfo
        return process.isLowPowerModeEnabled || process.thermalState == .serious || process.thermalState == .critical
    }
}
