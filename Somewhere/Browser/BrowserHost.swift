import AppKit
import os

/// Talks to the Chrome extension on stdin and stdout, in Chrome's native messaging format: each
/// message is JSON with its length in front, as four bytes. Chrome starts one for every save and
/// closes stdin when it is done.
enum BrowserHost {
    /// The most Chrome sends in one message. A length over this means the stream is broken.
    private static let maxMessageLength = 64 * 1024 * 1024

    /// Serves until Chrome closes stdin. Returns the process's exit code.
    static func run(arguments: [String]) -> Int32 {
        // Chrome only starts Somewhere for the extensions it lists; this keeps that true if the file is changed.
        guard arguments.dropFirst().first == BrowserConnection.origin else {
            log("Somewhere only answers its own extension.")
            return 1
        }
        // Only messages may reach stdout, so anything a framework prints goes to stderr instead.
        let output = dup(STDOUT_FILENO)
        guard output >= 0, dup2(STDERR_FILENO, STDOUT_FILENO) >= 0 else { return 1 }
        signal(SIGPIPE, SIG_IGN)

        do {
            let session = BrowserSession(store: LibraryStore(rootURL: try LibraryStore.currentRootURL()), browser: browser())
            // Also when a message can't be read, so no half-sent file is left behind.
            defer { wait { await session.close() } }
            while let data = readMessage(from: .standardInput) {
                let message = try JSONDecoder().decode(JSONValue.self, from: data)
                guard let reply = wait({ await session.reply(to: message) }) else { continue }
                try write(reply, to: FileHandle(fileDescriptor: output))
            }
            return 0
        } catch {
            log("Somewhere could not answer Chrome: \(error)")
            return 1
        }
    }

    /// The browser that started this process.
    private static func browser() -> FrontmostApp {
        if let app = NSRunningApplication(processIdentifier: getppid()), let bundleID = app.bundleIdentifier {
            return FrontmostApp(name: app.localizedName, bundleID: bundleID)
        }
        return FrontmostApp(name: "Google Chrome", bundleID: "com.google.Chrome")
    }

    private static func log(_ message: String) {
        FileHandle.standardError.write(Data((message + "\n").utf8))
    }

    // MARK: - Messages

    static func readMessage(from file: FileHandle) -> Data? {
        guard let header = read(4, from: file) else { return nil }
        let length = header.withUnsafeBytes { Int($0.loadUnaligned(as: UInt32.self)) }
        guard length <= maxMessageLength else { return nil }
        return read(length, from: file)
    }

    static func write(_ message: JSONValue, to file: FileHandle) throws {
        let body = message.line
        let header = withUnsafeBytes(of: UInt32(body.count)) { Data($0) }
        try file.write(contentsOf: header + body)
    }

    /// Exactly `count` bytes, or `nil` when the stream ends first.
    private static func read(_ count: Int, from file: FileHandle) -> Data? {
        var data = Data()
        while data.count < count {
            guard let more = try? file.read(upToCount: count - data.count), !more.isEmpty else { return nil }
            data.append(more)
        }
        return data
    }

    /// Nothing else runs in this process, so it can simply wait for each answer.
    @discardableResult
    private static func wait<T: Sendable>(_ work: @escaping @Sendable () async -> T) -> T {
        let result = OSAllocatedUnfairLock<T?>(initialState: nil)
        let done = DispatchSemaphore(value: 0)
        Task.detached(priority: .userInitiated) {
            let value = await work()
            result.withLock { $0 = value }
            done.signal()
        }
        done.wait()
        return result.withLock { $0 }!
    }
}
