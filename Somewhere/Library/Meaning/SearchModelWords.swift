import Foundation
import MLXLMCommon

/// Cuts text into the numbered pieces the search model reads, exactly as the one it was trained with does.
///
/// It starts from single characters and keeps joining the two neighbours whose join comes first in line, until
/// none can be joined. Works on bytes, as Swift takes "é" written in two ways for the same text and the model doesn't.
struct SearchModelWords: Tokenizer {
    private struct Piece {
        let number: Int
        /// Lower is joined sooner. `nil` for one that isn't made by joining.
        let order: Int32?
    }

    private let pieces: [ArraySlice<UInt8>: Piece]
    /// Where each piece is in `bytes`, by its number.
    private let ranges: [Range<Int>]
    private let bytes: [UInt8]

    /// `words.bin`, as scripts/get-search-model writes it.
    init(contentsOf url: URL) throws {
        let bytes = [UInt8](try Data(contentsOf: url))
        var ranges: [Range<Int>] = [], pieces: [ArraySlice<UInt8>: Piece] = [:]
        ranges.reserveCapacity(300_000)
        pieces.reserveCapacity(300_000)
        var place = 0
        while place < bytes.count {
            guard place + 6 <= bytes.count else { throw CocoaError(.fileReadCorruptFile) }
            let order = Int32(bitPattern: (0..<4).reduce(UInt32(0)) { $0 | UInt32(bytes[place + $1]) << (8 * UInt32($1)) })
            let start = place + 6, end = start + Int(bytes[place + 4]) + Int(bytes[place + 5]) << 8
            guard end <= bytes.count else { throw CocoaError(.fileReadCorruptFile) }
            pieces[bytes[start..<end]] = Piece(number: ranges.count, order: order < 0 ? nil : order)
            ranges.append(start..<end)
            place = end
        }
        self.bytes = bytes
        self.pieces = pieces
        self.ranges = ranges
    }

    /// Two neighbours that can be joined.
    private struct Join {
        let order: Int32
        /// Where the first starts and the second ends.
        let start: Int
        let end: Int

        func isBefore(_ other: Join) -> Bool { (order, start) < (other.order, other.start) }
    }

    func encode(text: String, addSpecialTokens: Bool) -> [Int] {
        let text = [UInt8](text.replacing(" ", with: "▁").utf8)
        // Each piece so far is known by where it starts. `ends` says where it stops, `before` where the one before starts.
        var ends = [Int](repeating: 0, count: text.count), before = [Int](repeating: -1, count: text.count + 1)
        var start = 0
        while start < text.count {
            var end = start + 1
            while end < text.count, text[end] & 0b1100_0000 == 0b1000_0000 { end += 1 }
            ends[start] = end
            before[end] = start
            start = end
        }
        var joins = Heap()
        func consider(_ start: Int) {
            guard start >= 0, ends[start] < text.count else { return }
            let end = ends[ends[start]]
            if let order = pieces[text[start..<end]]?.order { joins.insert(Join(order: order, start: start, end: end)) }
        }
        start = 0
        while start < text.count {
            consider(start)
            start = ends[start]
        }
        while let join = joins.popFirst() {
            let middle = ends[join.start]
            // Either may have been joined to something else meanwhile.
            guard middle > join.start, middle < join.end, ends[middle] == join.end else { continue }
            ends[join.start] = join.end
            ends[middle] = 0
            before[join.end] = join.start
            consider(join.start)
            consider(before[join.start])
        }
        var numbers = addSpecialTokens ? [convertTokenToId("<bos>")].compactMap { $0 } : []
        start = 0
        while start < text.count {
            let piece = text[start..<ends[start]]
            if let known = pieces[piece] {
                numbers.append(known.number)
            } else {
                numbers += piece.compactMap { convertTokenToId(String(format: "<0x%02X>", $0)) }
            }
            start = ends[start]
        }
        return numbers
    }

    func convertTokenToId(_ token: String) -> Int? { pieces[[UInt8](token.utf8)[...]]?.number }

    func convertIdToToken(_ id: Int) -> String? {
        ranges.indices.contains(id) ? String(decoding: bytes[ranges[id]], as: UTF8.self) : nil
    }

    func decode(tokenIds: [Int], skipSpecialTokens: Bool) -> String {
        tokenIds.compactMap(convertIdToToken).joined().replacing("▁", with: " ")
    }

    var bosToken: String? { "<bos>" }
    var eosToken: String? { "<eos>" }
    var unknownToken: String? { "<unk>" }

    /// For models that chat.
    func applyChatTemplate(
        messages: [[String: any Sendable]], tools: [[String: any Sendable]]?, additionalContext: [String: any Sendable]?
    ) throws -> [Int] {
        throw CocoaError(.featureUnsupported)
    }

    /// The joins left to make, the next one first.
    private struct Heap {
        private var joins: [Join] = []

        mutating func insert(_ join: Join) {
            joins.append(join)
            var child = joins.count - 1
            while child > 0, joins[child].isBefore(joins[(child - 1) / 2]) {
                joins.swapAt(child, (child - 1) / 2)
                child = (child - 1) / 2
            }
        }

        mutating func popFirst() -> Join? {
            guard let first = joins.first else { return nil }
            let last = joins.removeLast()
            guard !joins.isEmpty else { return first }
            joins[0] = last
            var parent = 0
            while true {
                var next = parent
                for child in [2 * parent + 1, 2 * parent + 2] where child < joins.count && joins[child].isBefore(joins[next]) { next = child }
                guard next != parent else { return first }
                joins.swapAt(parent, next)
                parent = next
            }
        }
    }
}
