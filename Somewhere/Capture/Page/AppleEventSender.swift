import AppKit

/// Sends Apple Events to an app that is already running. A protocol so tests can answer in place of
/// a real browser. Both calls wait for the other app or the user, so never make them on the main thread.
protocol AppleEventSending: Sendable {
    /// Whether Somewhere may ask the app anything. macOS shows its own question the first time, and
    /// this waits for the answer. `noErr` when it may.
    func permission(toAutomate processID: pid_t) -> OSStatus

    /// The app's reply. Throws an `NSError` with the `OSStatus` as its code when there is none.
    func send(_ event: NSAppleEventDescriptor, timeout: TimeInterval) throws -> NSAppleEventDescriptor
}

struct AppleEventSender: AppleEventSending {
    func permission(toAutomate processID: pid_t) -> OSStatus {
        let target = NSAppleEventDescriptor(processIdentifier: processID)
        guard let address = target.aeDesc else { return OSStatus(procNotFound) }
        return withExtendedLifetime(target) {
            AEDeterminePermissionToAutomateTarget(address, typeWildCard, typeWildCard, true)
        }
    }

    func send(_ event: NSAppleEventDescriptor, timeout: TimeInterval) throws -> NSAppleEventDescriptor {
        try event.sendEvent(options: [.waitForReply, .neverInteract], timeout: timeout)
    }
}
