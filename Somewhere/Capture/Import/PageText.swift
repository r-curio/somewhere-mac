import Foundation

/// The text of a web page, without the menus, buttons and other short lines around it. Read without running or
/// drawing the page, in one go from start to end, as some pages are megabytes long.
struct PageText {
    private let html: [UInt8]
    private var place = 0
    private var line: [UInt8] = []
    private var lines: [String] = []
    /// How many lines came before the part the page says is its text.
    private var start: (main: Int?, article: Int?)
    private var endsWithBreak = false

    /// Shorter ones are mostly buttons and menus.
    private static let shortest = 40

    static func lines(in html: String) -> [String] {
        var page = PageText(html: Array(html.utf8))
        page.read()
        let whole = page.lines
        guard let start = page.start.main ?? page.start.article else { return whole }
        // Some use those names for a card at the side, or leave most of their text out of it.
        let own = Array(whole[start...]), length = { (lines: [String]) in lines.reduce(0) { $0 + $1.count } }
        return length(own) * 4 >= length(whole) ? own : whole
    }

    private init(html: [UInt8]) {
        self.html = html
    }

    private mutating func read() {
        while place < html.count {
            guard html[place] == UInt8(ascii: "<") else {
                line.append(html[place])
                if !Self.isSpace(html[place]) { endsWithBreak = false }
                place += 1
                continue
            }
            if starts(with: "<!--", at: place) {
                place = find("-->", from: place + 4).map { $0 + 3 } ?? html.count
            } else if let tag = tag(at: place) {
                place = tag.end
                handle(tag)
            } else {
                line.append(html[place])
                place += 1
            }
        }
        finishLine()
    }

    private mutating func handle(_ tag: Tag) {
        if tag.name == "br" {
            // One is a new line in the same paragraph. Two are how older pages start another.
            if endsWithBreak { finishLine() } else { line.append(UInt8(ascii: " ")) }
            endsWithBreak = true
            return
        }
        guard !Self.inline.contains(tag.name) else { return }
        finishLine()
        guard !tag.isClosing else { return }
        switch tag.name {
        case "main": start.main = start.main ?? lines.count
        case "article": start.article = start.article ?? lines.count
        case let name where Self.code.contains(name): place = find("</" + name, from: place) ?? html.count
        case let name where Self.around.contains(name): place = end(of: name) ?? place
        default: break
        }
    }

    private mutating func finishLine() {
        defer {
            line.removeAll(keepingCapacity: true)
            endsWithBreak = false
        }
        guard line.count >= Self.shortest else { return }
        let text = SearchMatch.singleLine(PageDetails.decoded(String(decoding: line, as: UTF8.self)))
        if text.count >= Self.shortest { lines.append(text) }
    }

    /// Part of a line, so they don't end it.
    private static let inline: Set<String> = [
        "a", "abbr", "acronym", "b", "bdi", "bdo", "big", "cite", "code", "data", "del", "dfn", "em", "font", "i", "img", "ins", "kbd", "label",
        "mark", "q", "s", "samp", "small", "span", "strike", "strong", "sub", "sup", "time", "tt", "u", "var", "wbr",
    ]
    /// What is in these isn't marked up, or isn't shown.
    private static let code: Set<String> = ["script", "style", "template", "noscript", "svg", "textarea", "title"]
    private static let around: Set<String> = ["nav", "footer", "aside", "button", "select", "dialog"]

    // MARK: - Tags

    private struct Tag {
        let name: String
        let isClosing: Bool
        /// Just after its ">".
        let end: Int
    }

    private func tag(at start: Int) -> Tag? {
        var place = start + 1
        let isClosing = place < html.count && html[place] == UInt8(ascii: "/")
        if isClosing { place += 1 }
        // "<!doctype html>"
        if place < html.count, html[place] == UInt8(ascii: "!") { place += 1 }
        let first = place
        while place < html.count, Self.isLetterOrDigit(html[place]) || html[place] == UInt8(ascii: "-") { place += 1 }
        // "3 < 4" is text.
        guard place > first, !Self.isDigit(html[first]) else { return nil }
        let name = String(decoding: html[first..<place], as: UTF8.self).lowercased()
        var last: UInt8 = 0
        while place < html.count, html[place] != UInt8(ascii: ">") {
            let character = html[place]
            // A ">" can be in a value. A quote that is never closed isn't one.
            if last == UInt8(ascii: "="), character == UInt8(ascii: "\"") || character == UInt8(ascii: "'"),
               let close = html[(place + 1)...].firstIndex(of: character) { place = close }
            if !Self.isSpace(character) { last = character }
            place += 1
        }
        return Tag(name: name, isClosing: isClosing, end: min(place + 1, html.count))
    }

    /// Where the one that has just been opened is closed. `nil` when it never is, so the rest isn't lost.
    private func end(of name: String) -> Int? {
        var place = place, depth = 1
        while let next = html[place...].firstIndex(of: UInt8(ascii: "<")) {
            if starts(with: "<!--", at: next) {
                place = find("-->", from: next + 4) ?? html.count
            } else if let tag = tag(at: next) {
                place = tag.end
                if tag.name == name { depth += tag.isClosing ? -1 : 1 }
                if depth == 0 { return place }
                if !tag.isClosing, Self.code.contains(tag.name) { place = find("</" + tag.name, from: place) ?? html.count }
            } else {
                place = next + 1
            }
        }
        return nil
    }

    /// `text` in small letters. Finds capitals too.
    private func find(_ text: String, from start: Int) -> Int? {
        var place = start
        let first = text.utf8.first
        while place < html.count, let next = html[place...].firstIndex(where: { $0 == first }) {
            if starts(with: text, at: next) { return next }
            place = next + 1
        }
        return nil
    }

    private func starts(with text: String, at place: Int) -> Bool {
        let text = text.utf8
        guard place + text.count <= html.count else { return false }
        return zip(html[place...], text).allSatisfy { $0 == $1 || (Self.isLetterOrDigit($0) && $0 | 0x20 == $1) }
    }

    private static func isSpace(_ byte: UInt8) -> Bool { byte == 0x20 || (0x09...0x0D).contains(byte) }
    private static func isDigit(_ byte: UInt8) -> Bool { (0x30...0x39).contains(byte) }
    private static func isLetterOrDigit(_ byte: UInt8) -> Bool { isDigit(byte) || (0x61...0x7A).contains(byte | 0x20) }
}
