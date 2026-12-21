import Darwin

// `Somewhere mcp` is the same program as a command line server. It has to branch off here, before
// SwiftUI starts, so it never shows an icon or takes over the app's shortcuts.
if CommandLine.arguments.dropFirst().first == "mcp" {
    exit(MCPServer.run())
} else if BrowserConnection.isLaunch(CommandLine.arguments) {
    // Chrome starts Somewhere this way when its extension saves something.
    exit(BrowserHost.run(arguments: CommandLine.arguments))
} else {
    SomewhereApp.main()
}
