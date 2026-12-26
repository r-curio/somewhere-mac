import Foundation

extension URL {
    /// Two addresses of the same page, whichever part of it they point to.
    func isSamePage(as other: URL) -> Bool {
        pageAddress == other.pageAddress
    }

    private var pageAddress: String {
        // Some sites keep their pages after the "#", as in "#/settings".
        guard let fragment = fragment(percentEncoded: true), !fragment.hasPrefix("/"), !fragment.hasPrefix("!") else { return absoluteString }
        return String(absoluteString.dropLast(fragment.count + 1))
    }
}

extension Item {
    /// Whether this is `page` saved as a link, which is what makes saving it again a duplicate.
    /// Look only through `LibraryStore.allItems()`, so a link in the Trash never counts.
    func isLink(to page: URL) -> Bool {
        type == .link && source.url?.isSamePage(as: page) == true
    }

    /// Whether these words were saved as a quote before. The same words on another page are another quote.
    func isQuote(_ words: String, from page: URL?) -> Bool {
        guard type == .quote, text == words else { return false }
        guard let page else { return source.url == nil }
        return source.url?.isSamePage(as: page) == true
    }
}
