import Foundation
import OSLog
import UniformTypeIdentifiers

/// Reads the page behind a link dropped on or pasted into Somewhere, for its title and lead picture.
/// The link is already saved by then, so a slow or missing page costs nothing but the picture.
struct LinkReader: Sendable {
    private static let logger = Logger(subsystem: "com.rcurio.Nen", category: "Links")
    private static let timeout: TimeInterval = 15
    /// Everything needed is near the top of a page.
    private static let maxPageBytes = 3_000_000
    private static let maxPictureBytes = 30_000_000

    private let session: URLSession

    init(configuration: URLSessionConfiguration = .ephemeral) {
        configuration.timeoutIntervalForRequest = Self.timeout
        configuration.timeoutIntervalForResource = Self.timeout * 2
        // Many sites send nothing useful to an app they don't know.
        configuration.httpAdditionalHeaders = [
            "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15",
            "Accept-Language": Locale.preferredLanguages.prefix(3).joined(separator: ", "),
        ]
        session = URLSession(configuration: configuration)
    }

    /// In the background, with nothing said if it fails.
    static func fill(_ item: Item, in store: LibraryStore) {
        Task.detached(priority: .utility) {
            do {
                try await LinkReader().fill(item, in: store)
            } catch {
                logger.info("Could not read a link's page: \(error)")
            }
        }
    }

    func fill(_ item: Item, in store: LibraryStore) async throws {
        defer { session.finishTasksAndInvalidate() }
        guard let url = item.source.url else { return }
        let folder = FileManager.default.temporaryDirectory.appending(path: "Somewhere-link-\(item.id.uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let (data, response) = try await loadPage(url)
        guard response.mimeType?.contains("html") == true else {
            // A link straight to a picture is its own picture.
            let picture = response.mimeType?.hasPrefix("image/") == true ? await picture(at: [url], named: "picture", in: folder) : nil
            if picture != nil { try await store.fillLink(itemID: item.id, title: "", picture: picture, icon: nil) }
            return
        }
        let html = Self.text(data, response: response), page = PageDetails(html: html, at: response.url ?? url)
        // For search. They can be read again later, so losing them here doesn't matter.
        if UserDefaults.standard.isOnByDefault(WordMeaning.settingKey) { try? store.keepPageWords(Self.words(of: page, in: html), of: item.id) }
        let picture = await picture(at: [page.image].compactMap { $0 }, named: "picture", in: folder)
        let icon = picture == nil ? await self.picture(at: page.icons, named: "icon", in: folder) : nil
        try await store.fillLink(itemID: item.id, title: String(page.title.prefix(200)), picture: picture, icon: icon, details: page.details)
    }

    /// What the page says, for AI to read. Empty for a page that is gone or has no words. Throws when it can't be
    /// read now.
    func words(at url: URL) async throws -> String {
        defer { session.finishTasksAndInvalidate() }
        do {
            let (data, response) = try await loadPage(url)
            guard response.mimeType?.contains("html") == true else { return "" }
            let html = Self.text(data, response: response), page = PageDetails(html: html, at: response.url ?? url)
            return Self.words(of: page, in: html)
        } catch URLError.resourceUnavailable, URLError.appTransportSecurityRequiresSecureConnection {
            return ""
        }
    }

    private static func words(of page: PageDetails, in html: String) -> String {
        ([page.title, page.description] + PageText.lines(in: html)).filter { !$0.isEmpty }.joined(separator: "\n")
    }

    private func loadPage(_ url: URL) async throws -> (Data, HTTPURLResponse) {
        try await load(url, limit: Self.maxPageBytes, accept: "text/html,application/xhtml+xml,*/*;q=0.8", cutsShort: true)
    }

    /// The first of `urls` that is a picture Somewhere can read.
    private func picture(at urls: [URL], named name: String, in folder: URL) async -> URL? {
        for (index, url) in urls.prefix(4).enumerated() {
            guard let (data, _) = try? await load(url, limit: Self.maxPictureBytes, accept: "image/*,*/*;q=0.5", cutsShort: false) else { continue }
            let file = folder.appending(path: "\(name)-\(index)", directoryHint: .notDirectory)
            guard (try? data.write(to: file)) != nil,
                  let type = FileSniffer.type(of: file), [.image, .gif].contains(PasteboardImport.pictureType(for: type)),
                  let fileExtension = type.preferredFilenameExtension else { continue }
            let named = file.appendingPathExtension(fileExtension)
            if (try? FileManager.default.moveItem(at: file, to: named)) != nil { return named }
        }
        return nil
    }

    private func load(_ url: URL, limit: Int, accept: String, cutsShort: Bool) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: url)
        request.setValue(accept, forHTTPHeaderField: "Accept")
        let (bytes, response) = try await session.bytes(for: request)
        guard let response = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        switch response.statusCode {
        case 200..<300: break
        // Too slow, or asked too often.
        case 408, 429: throw URLError(.badServerResponse)
        case 400..<500: throw URLError(.resourceUnavailable)
        default: throw URLError(.badServerResponse)
        }
        if !cutsShort, response.expectedContentLength > Int64(limit) { throw URLError(.dataLengthExceedsMaximum) }
        var data = Data()
        for try await byte in bytes {
            data.append(byte)
            if data.count >= limit {
                if cutsShort { break }
                throw URLError(.dataLengthExceedsMaximum)
            }
        }
        return (data, response)
    }

    /// In the encoding the server or the page names, else UTF-8.
    static func text(_ data: Data, response: HTTPURLResponse) -> String {
        let start = String(decoding: data.prefix(2048), as: UTF8.self)
        let named = response.textEncodingName ?? start.firstMatch(of: /(?i)charset\s*=\s*["']?([a-z0-9_\-]+)/).map { String($0.output.1) }
        if let named {
            let encoding = CFStringConvertIANACharSetNameToEncoding(named as CFString)
            if encoding != kCFStringEncodingInvalidId {
                let encoding = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(encoding))
                // A page cut short can end part way through a character.
                for cut in 0...3 where data.count > cut {
                    if let text = String(data: data.dropLast(cut), encoding: encoding) { return text }
                }
            }
        }
        return String(decoding: data, as: UTF8.self)
    }
}
