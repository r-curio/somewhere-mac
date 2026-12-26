import AppKit
import OSLog

/// The page a browser has in front.
struct BrowserTab: Equatable, Sendable {
    /// Whatever the browser shows, which may not be a web page: `chrome://settings`, say.
    /// `PasteboardImport.webAddress` tells the ones that are.
    var url: URL
    /// Empty when the browser didn't give one.
    var title: String
}

enum BrowserTabResult: Equatable, Sendable {
    case tab(BrowserTab)
    /// The browser has no window open, or an empty tab.
    case noTab
    /// Not a browser Somewhere can ask.
    case unsupportedApp
    /// The user, or whoever manages the Mac, has Automation turned off for this browser.
    case notAllowed
    /// The browser quit, or didn't answer in time.
    case failed
}

/// Asks a running browser for the address and title of its front tab, with Apple Events.
///
/// Take the app from `NSWorkspace.shared.frontmostApplication` before showing anything. Events go to
/// its process rather than its bundle ID, so a browser that has quit is never opened again, and of
/// two copies of Chrome the one in front answers.
struct BrowserTabReader: Sendable {
    private static let logger = Logger(subsystem: "com.rcurio.Nen", category: "BrowserTab")
    /// For each question. Browsers answer at once unless they are stuck.
    private static let timeout: TimeInterval = 5
    private static let maxTitleLength = 200

    var events: any AppleEventSending = AppleEventSender()

    static func isSupported(bundleID: String?) -> Bool {
        BrowserTerms(bundleID: bundleID) != nil
    }

    /// The first call for each browser makes macOS ask the user, and waits for the answer.
    func frontTab(bundleID: String?, processID: pid_t) async -> BrowserTabResult {
        guard let terms = BrowserTerms(bundleID: bundleID) else { return .unsupportedApp }
        // On a thread of its own: the wait would hold up the main thread, or one of the few that tasks share.
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(returning: read(terms, from: processID))
            }
        }
    }

    private func read(_ terms: BrowserTerms, from processID: pid_t) -> BrowserTabResult {
        // Asked on its own first, so the time the user takes to answer macOS isn't cut short by the timeout.
        let permission = events.permission(toAutomate: processID)
        guard permission == noErr else { return Self.result(for: permission) }

        let address: String?
        do {
            address = try text(terms.url, of: terms, from: processID)
        } catch {
            return Self.result(for: OSStatus(truncatingIfNeeded: (error as NSError).code))
        }
        guard let url = address.flatMap(URL.init(string:)) else { return .noTab }
        // A page without a title is still worth having.
        let title = (try? text(terms.title, of: terms, from: processID)) ?? ""
        let words = title.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return .tab(BrowserTab(url: url, title: String(words.prefix(Self.maxTitleLength))))
    }

    /// `nil` when the browser answers that there is no such thing, as on an empty tab.
    private func text(_ property: OSType, of terms: BrowserTerms, from processID: pid_t) throws -> String? {
        let reply = try events.send(terms.question(property, to: processID), timeout: Self.timeout)
        if let code = reply.paramDescriptor(forKeyword: AEKeyword(keyErrorNumber))?.int32Value, code != noErr {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(code))
        }
        // AppleScript's `missing value` is a type code, and would read as the text "msng".
        guard let answer = reply.paramDescriptor(forKeyword: AEKeyword(keyDirectObject)), answer.descriptorType != typeType,
              let text = answer.stringValue, !text.isEmpty else { return nil }
        return text
    }

    private static func result(for status: OSStatus) -> BrowserTabResult {
        switch Int(status) {
        case errAEEventNotPermitted, errAEEventWouldRequireUserConsent:
            return .notAllowed
        case errAENoSuchObject, errAEIllegalIndex:
            return .noTab
        default:
            logger.error("The browser didn’t give its front tab: \(status, privacy: .public)")
            return .failed
        }
    }
}

/// The codes a browser's scripting dictionary uses for its front tab. They are what AppleScript turns
/// `URL of active tab of front window` into, so no script has to be compiled or run.
struct BrowserTerms: Equatable, Sendable {
    var window: OSType
    var tab: OSType
    var url: OSType
    var title = OSType(pName)

    static let safari = BrowserTerms(window: code("cwin"), tab: code("cTab"), url: code("pURL"))
    /// Chrome and the browsers built from it, which keep its dictionary.
    static let chromium = BrowserTerms(window: code("cwin"), tab: code("acTa"), url: code("URL "))
    /// Reads like Chrome's in a script, but its windows have a code of their own.
    static let arc = BrowserTerms(window: code("WiND"), tab: code("acTa"), url: code("URL "))

    private init(window: OSType, tab: OSType, url: OSType) {
        self.window = window
        self.tab = tab
        self.url = url
    }

    /// `nil` for an app that isn't a browser Somewhere knows.
    init?(bundleID: String?) {
        switch bundleID {
        case "com.apple.Safari", "com.apple.SafariTechnologyPreview":
            self = .safari
        case "company.thebrowser.Browser":
            self = .arc
        case "com.google.Chrome", "com.google.Chrome.beta", "com.google.Chrome.dev", "com.google.Chrome.canary",
             "org.chromium.Chromium",
             "com.brave.Browser", "com.brave.Browser.beta", "com.brave.Browser.nightly",
             "com.microsoft.edgemac", "com.microsoft.edgemac.Beta", "com.microsoft.edgemac.Dev", "com.microsoft.edgemac.Canary",
             "com.vivaldi.Vivaldi", "com.vivaldi.Vivaldi.snapshot":
            self = .chromium
        default:
            return nil
        }
    }

    /// The event for `get <property> of <front tab> of window 1`.
    func question(_ property: OSType, to processID: pid_t) -> NSAppleEventDescriptor {
        let event = NSAppleEventDescriptor(
            eventClass: AEEventClass(kAECoreSuite), eventID: AEEventID(kAEGetData),
            targetDescriptor: NSAppleEventDescriptor(processIdentifier: processID),
            returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID)
        )
        let frontWindow = Self.specifier(
            of: window, form: OSType(formAbsolutePosition), data: NSAppleEventDescriptor(int32: 1), in: .null()
        )
        event.setParam(Self.property(property, of: Self.property(tab, of: frontWindow)), forKeyword: AEKeyword(keyDirectObject))
        return event
    }

    private static func property(_ code: OSType, of container: NSAppleEventDescriptor) -> NSAppleEventDescriptor {
        specifier(of: OSType(cProperty), form: OSType(formPropertyID), data: NSAppleEventDescriptor(typeCode: code), in: container)
    }

    /// How Apple Events point at something: what kind it is, how it is picked out, and what it is in.
    private static func specifier(
        of kind: OSType, form: OSType, data: NSAppleEventDescriptor, in container: NSAppleEventDescriptor
    ) -> NSAppleEventDescriptor {
        let record = NSAppleEventDescriptor.record()
        record.setDescriptor(NSAppleEventDescriptor(typeCode: kind), forKeyword: AEKeyword(keyAEDesiredClass))
        record.setDescriptor(NSAppleEventDescriptor(enumCode: form), forKeyword: AEKeyword(keyAEKeyForm))
        record.setDescriptor(data, forKeyword: AEKeyword(keyAEKeyData))
        record.setDescriptor(container, forKeyword: AEKeyword(keyAEContainer))
        return record.coerce(toDescriptorType: DescType(typeObjectSpecifier)) ?? record
    }

    private static func code(_ text: StaticString) -> OSType {
        "\(text)".utf8.reduce(0) { $0 << 8 | OSType($1) }
    }
}
