import AVFoundation
import Foundation

/// Downloads a single YouTube video using tools installed on the Mac.
struct YouTubeDownload: Sendable {
    enum Failure: String, Error {
        case youtubeSetup
        case youtubeDownload
    }

    // A native messaging host launched by Chrome doesn't get the shell's Homebrew PATH.
    var binDirectories = ["/opt/homebrew/bin", "/usr/local/bin"]

    static func videoURL(_ address: String) -> URL? {
        guard let page = URLComponents(string: address),
              let scheme = page.scheme?.lowercased(), ["https", "http"].contains(scheme),
              page.user == nil, page.password == nil, page.port == nil else { return nil }
        let parts = page.path.split(separator: "/")
        let id: String?
        switch page.host?.lowercased() {
        case "youtu.be" where parts.count == 1:
            id = parts.first.map(String.init)
        case "youtube.com", "www.youtube.com", "m.youtube.com":
            if page.path == "/watch" {
                id = page.queryItems?.first(where: { $0.name == "v" })?.value
            } else if parts.count == 2, ["shorts", "live"].contains(parts[0]) {
                id = String(parts[1])
            } else {
                id = nil
            }
        default:
            id = nil
        }
        guard let id, id.wholeMatch(of: /[a-zA-Z0-9_-]{11}/) != nil else { return nil }
        return URL(string: "https://www.youtube.com/watch?v=\(id)")
    }

    func download(_ url: URL, in folder: URL) async throws -> (file: URL, title: String?) {
        guard let downloader = executable("yt-dlp"), let ffmpeg = executable("ffmpeg") else {
            throw Failure.youtubeSetup
        }
        let runtime: String
        if let deno = executable("deno") {
            runtime = "deno:\(deno.path)"
        } else if let node = executable("node") {
            runtime = "node:\(node.path)"
        } else {
            throw Failure.youtubeSetup
        }

        let process = Process()
        process.executableURL = downloader
        process.currentDirectoryURL = folder
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.arguments = [
            "--ignore-config", "--no-plugin-dirs", "--no-playlist", "--no-simulate", "--no-progress",
            "--no-js-runtimes", "--js-runtimes", runtime, "--ffmpeg-location", ffmpeg.path,
            "--socket-timeout", "30", "--retries", "2", "--fragment-retries", "2", "--abort-on-unavailable-fragments",
            "--match-filters", "!is_live & !is_upcoming",
            "--format", "bv[ext=mp4][vcodec^=avc1]+ba[ext=m4a]/b[ext=mp4][vcodec^=avc1]",
            "--merge-output-format", "mp4", "--output", "video.%(ext)s",
            "--print-to-file", "after_move:%(title)j", "title.json",
            "--", url.absoluteString,
        ]
        let status = try await withCheckedThrowingContinuation { (completion: CheckedContinuation<Int32, Error>) in
            process.terminationHandler = { completion.resume(returning: $0.terminationStatus) }
            do {
                try process.run()
            } catch {
                completion.resume(throwing: Failure.youtubeSetup)
            }
        }
        let file = folder.appending(path: "video.mp4")
        guard status == 0, FileSniffer.type(of: file) == .mpeg4Movie,
              (try? await AVURLAsset(url: file).load(.isPlayable)) == true else {
            throw Failure.youtubeDownload
        }
        let title = (try? Data(contentsOf: folder.appending(path: "title.json")))
            .flatMap { try? JSONDecoder().decode(String.self, from: $0) }
        return (file, title)
    }

    private func executable(_ name: String) -> URL? {
        binDirectories.map { URL(fileURLWithPath: $0, isDirectory: true).appending(path: name) }
            .first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }
}
