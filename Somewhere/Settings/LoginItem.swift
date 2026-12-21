import Observation
import ServiceManagement

/// macOS's list of what opens at login. Behind a protocol so tests and test copies of Somewhere never
/// put themselves on the real one.
@MainActor
protocol LoginItemService {
    var status: SMAppService.Status { get }
    func register() throws
    func unregister() throws
}

/// Somewhere itself, in System Settings under Login Items.
struct MainAppLoginItem: LoginItemService {
    var status: SMAppService.Status { SMAppService.mainApp.status }
    func register() throws { try SMAppService.mainApp.register() }
    func unregister() throws { try SMAppService.mainApp.unregister() }
}

/// The "Open at login" switch. macOS owns the answer, so nothing is stored here: it can be
/// changed in System Settings at any time.
@MainActor
@Observable
final class LoginItem {
    private(set) var status: SMAppService.Status
    var couldNotChange = false

    @ObservationIgnored private let service: any LoginItemService

    init(service: any LoginItemService = LoginItem.defaultService) {
        self.service = service
        status = service.status
    }

    /// On while waiting for approval too, because Somewhere has been asked to open at login.
    var isOn: Bool { status == .enabled || status == .requiresApproval }
    var needsApproval: Bool { status == .requiresApproval }

    func refresh() {
        status = service.status
    }

    func set(_ isOn: Bool) {
        do {
            if isOn { try service.register() } else { try service.unregister() }
        } catch {
            // Registering also throws when it only needs approval, which the row says itself.
            couldNotChange = !(isOn && service.status == .requiresApproval)
        }
        refresh()
    }

    static func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    private static var defaultService: any LoginItemService {
        #if DEBUG
        // `-SomewhereFakeLoginItem works|needsApproval|fails` tries the switch without touching this Mac.
        if let kind = UserDefaults.standard.string(forKey: "SomewhereFakeLoginItem") { return FakeLoginItem(kind) }
        #endif
        return MainAppLoginItem()
    }
}

#if DEBUG
/// Stands in for macOS in tests and test copies.
final class FakeLoginItem: LoginItemService {
    struct Refused: Error {}

    private(set) var status = SMAppService.Status.notRegistered
    private let kind: String

    init(_ kind: String = "works") {
        self.kind = kind
    }

    func register() throws {
        if kind == "fails" { throw Refused() }
        status = kind == "needsApproval" ? .requiresApproval : .enabled
        if kind == "needsApproval" { throw Refused() }
    }

    func unregister() throws {
        status = .notRegistered
    }
}
#endif
