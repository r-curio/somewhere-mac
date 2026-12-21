import AppKit

/// The "MCP server" switch in Settings. Off until the user turns it on.
enum MCPSetting {
    static let key = "MCPServerEnabled"

    /// The switch as it is saved now, read by the server process before every answer.
    ///
    /// `UserDefaults` isn't used because it lets launch arguments override what is saved, so a
    /// client could turn the server on by itself, and it can lag behind a change by the app.
    static var isOn: Bool {
        guard let app = Bundle.main.bundleIdentifier as CFString? else { return false }
        CFPreferencesSynchronize(app, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        let value = CFPreferencesCopyValue(key as CFString, app, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        return value as? Bool ?? false
    }

    /// The program an AI app starts: this copy of Somewhere, wherever it is.
    static var command: String {
        (Bundle.main.executableURL ?? URL(filePath: CommandLine.arguments[0])).resolvingSymlinksInPath().path
    }

    /// Asks an AI app to set up the connection itself. In English whatever the app's language,
    /// since it is the AI app that reads it.
    static var prompt: String {
        """
        Connect Somewhere to this AI app. Somewhere keeps my saved images, links, quotes, notes and colours on this Mac, and has a read-only MCP server.

        1. Add an MCP server named "somewhere" to your own settings. Keep any servers already there. It runs locally over stdio.
           Command: \(command)
           Argument: mcp
        2. Tell me if I need to restart this app.
        3. Once it is connected, use the Somewhere "find" tool and tell me how many saves I have.

        If you can't change your own settings, show me exactly what to paste and where.
        """
    }

    /// What to paste into an AI app's configuration by hand.
    static var configuration: String {
        """
        {
          "mcpServers": {
            "somewhere": {
              "command": \(String(decoding: JSONValue.string(command).line, as: UTF8.self)),
              "args": ["mcp"]
            }
          }
        }
        """
    }

    static func copy(_ text: String, to pasteboard: NSPasteboard = .general) {
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }
}
