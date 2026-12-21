import Foundation
import os

/// Lets the Chrome extension reach Somewhere. Chrome starts the program named in a small file in its own
/// folder, and only for the extensions that file lists, so there is no server and no open port.
enum BrowserConnection {
    static let hostName = "com.rcurio.nen"
    /// Follows from `key` in `extension/manifest.json`. The Chrome Web Store may give the published
    /// extension another id, which then has to be added here.
    static let extensionID = "hmcnfocpccogidpknoakcjgpmgmjekai"

    static var origin: String { "chrome-extension://\(extensionID)/" }

    private static let logger = Logger(subsystem: "com.rcurio.Nen", category: "Browser")

    /// Whether Chrome started this process, which it shows by passing the extension's address first.
    static func isLaunch(_ arguments: [String]) -> Bool {
        arguments.dropFirst().first?.hasPrefix("chrome-extension://") == true
    }

    /// Writes the file that tells Chrome where Somewhere is. Done at every launch, as Somewhere may have moved.
    static func register(
        program: URL? = Bundle.main.executableURL,
        chromeFolder: URL = URL.applicationSupportDirectory.appending(path: "Google/Chrome", directoryHint: .isDirectory)
    ) {
        // macOS runs an app opened straight from a download at a temporary path that won't last.
        guard let program = program?.resolvingSymlinksInPath(), !program.path.contains("/AppTranslocation/") else { return }
        guard FileManager.default.fileExists(atPath: chromeFolder.path) else { return }
        do {
            let folder = chromeFolder.appending(path: "NativeMessagingHosts", directoryHint: .isDirectory)
            let file = folder.appending(path: "\(hostName).json", directoryHint: .notDirectory)
            let contents = manifest(program: program.path).line
            guard (try? Data(contentsOf: file)) != contents else { return }
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try contents.write(to: file, options: .atomic)
        } catch {
            logger.error("Could not connect Chrome: \(error)")
        }
    }

    static func manifest(program: String) -> JSONValue {
        [
            "name": .string(hostName),
            "description": "Saves to Somewhere",
            "path": .string(program),
            "type": "stdio",
            "allowed_origins": .strings([origin]),
        ]
    }
}
