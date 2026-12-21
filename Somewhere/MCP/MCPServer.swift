import Foundation

/// A read-only MCP server on stdin and stdout: JSON-RPC 2.0, one message per line.
///
/// Started by the user's AI client as `Somewhere mcp`. It answers one message at a time and ends when
/// the client closes stdin.
struct MCPServer {
    private let tools: MCPTools

    /// Newest first. A client asking for any other version is offered the newest of these.
    private static let protocolVersions = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]

    /// Serves until stdin closes. Returns the process's exit code.
    static func run() -> Int32 {
        guard MCPSetting.isOn else {
            log("Somewhere's MCP server is off. Turn it on in Somewhere's Settings, under AI.")
            return 1
        }
        // Only messages may reach stdout, so anything a framework prints goes to stderr instead.
        let output = dup(STDOUT_FILENO)
        guard output >= 0, dup2(STDERR_FILENO, STDOUT_FILENO) >= 0 else {
            log("Somewhere's MCP server could not open its output.")
            return 1
        }
        // A client that goes away should end the loop below, not kill the process mid-write.
        signal(SIGPIPE, SIG_IGN)

        do {
            let server = MCPServer(tools: MCPTools(library: LibraryReader(rootURL: try LibraryStore.currentRootURL())))
            while let line = readLine() {
                guard !line.allSatisfy(\.isWhitespace), let reply = server.reply(to: line) else { continue }
                guard write(reply.line + Data("\n".utf8), to: output) else { break }
            }
            return 0
        } catch {
            log("Somewhere's MCP server could not find the library: \(error)")
            return 1
        }
    }

    private static func log(_ message: String) {
        FileHandle.standardError.write(Data((message + "\n").utf8))
    }

    private static func write(_ data: Data, to file: Int32) -> Bool {
        data.withUnsafeBytes { buffer in
            var sent = 0
            while sent < buffer.count {
                let count = Darwin.write(file, buffer.baseAddress! + sent, buffer.count - sent)
                if count < 0, errno == EINTR { continue }
                guard count > 0 else { return false }
                sent += count
            }
            return true
        }
    }

    // MARK: - JSON-RPC

    private struct RPCError: Error {
        var code: Int
        var message: String

        static func invalidRequest(_ message: String) -> RPCError { RPCError(code: -32600, message: message) }
        static func invalidParams(_ message: String) -> RPCError { RPCError(code: -32602, message: message) }
    }

    private func reply(to line: String) -> JSONValue? {
        guard let message = try? JSONDecoder().decode(JSONValue.self, from: Data(line.utf8)) else {
            return Self.failure(RPCError(code: -32700, message: "Parse error: not valid JSON"), id: .null)
        }
        // Protocol 2025-03-26 lets a client send several messages at once.
        if case .array(let messages) = message, !messages.isEmpty {
            let replies = messages.compactMap(reply(toMessage:))
            return replies.isEmpty ? nil : .array(replies)
        }
        return reply(toMessage: message)
    }

    private func reply(toMessage message: JSONValue) -> JSONValue? {
        guard let fields = message.object else {
            return Self.failure(.invalidRequest("Invalid request: expected an object"), id: .null)
        }
        // An answer to a request, and this server never sends any.
        if fields["method"] == nil, fields["result"] != nil || fields["error"] != nil { return nil }

        let id: JSONValue
        switch fields["id"] {
        case .some(.string), .some(.int): id = fields["id"]!
        case nil: id = .null
        default: return Self.failure(.invalidRequest("Invalid request: id must be a string or a whole number"), id: .null)
        }
        guard fields["jsonrpc"] == "2.0", let method = fields["method"]?.string else {
            return Self.failure(.invalidRequest("Invalid request: expected jsonrpc \"2.0\" and a method"), id: id)
        }
        // Without an id it is a notification, which never gets a reply, not even an error.
        guard fields["id"] != nil else { return nil }

        do {
            let params = fields["params"] ?? [:]
            guard let params = params.object else { throw RPCError.invalidParams("params must be an object") }
            return ["jsonrpc": "2.0", "id": id, "result": try result(of: method, params: params)]
        } catch let error as RPCError {
            return Self.failure(error, id: id)
        } catch {
            return Self.failure(RPCError(code: -32603, message: "Internal error"), id: id)
        }
    }

    private static func failure(_ error: RPCError, id: JSONValue) -> JSONValue {
        ["jsonrpc": "2.0", "id": id, "error": ["code": .int(error.code), "message": .string(error.message)]]
    }

    // MARK: - Methods

    private func result(of method: String, params: [String: JSONValue]) throws -> JSONValue {
        switch method {
        case "initialize":
            guard let requested = params["protocolVersion"]?.string else {
                throw RPCError.invalidParams("protocolVersion must be a string")
            }
            let version = Self.protocolVersions.contains(requested) ? requested : Self.protocolVersions[0]
            let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
            return [
                "protocolVersion": .string(version),
                "capabilities": ["tools": [:]],
                "serverInfo": ["name": "somewhere", "title": "Somewhere", "version": .string(appVersion)],
                "instructions": .string(MCPTools.instructions),
            ]
        case "ping":
            return [:]
        case "tools/list":
            return ["tools": MCPTools.definitions]
        case "tools/call":
            return try callTool(params)
        default:
            throw RPCError(code: -32601, message: "Method not found: \(method)")
        }
    }

    /// Problems with the call itself are protocol errors. Anything the agent could put right is an
    /// ordinary result marked as an error, because that is what clients show to the agent.
    private func callTool(_ params: [String: JSONValue]) throws -> JSONValue {
        guard let name = params["name"]?.string else { throw RPCError.invalidParams("name must be a string") }
        guard MCPTools.names.contains(name) else { throw RPCError.invalidParams("Unknown tool: \(name)") }
        guard let arguments = (params["arguments"] ?? [:]).object else {
            throw RPCError.invalidParams("arguments must be an object")
        }
        // Checked every time: turning the server off also cuts off clients already connected.
        guard MCPSetting.isOn else {
            return Self.toolFailure("Somewhere's MCP server has been turned off. The user can turn it on in Somewhere's Settings, under AI.")
        }
        do {
            return ["content": .array(try tools.call(name, arguments: arguments)), "isError": false]
        } catch let error as MCPTools.ToolError {
            return Self.toolFailure(error.message)
        } catch {
            Self.log("\(name) failed: \(error)")
            return Self.toolFailure("Somewhere could not read the library. Try again in a moment.")
        }
    }

    private static func toolFailure(_ message: String) -> JSONValue {
        ["content": [["type": "text", "text": .string(message)]], "isError": true]
    }
}
