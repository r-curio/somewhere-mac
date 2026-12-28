import SwiftUI

/// Finds, ticks and creates the Spaces or tags of one or more saves. Stays open, so several can be chosen.
struct OrganiseChooser: View {
    enum Kind { case spaces, tags }

    enum Row: Hashable {
        case space(Space)
        case tag(String)
        case create(String)
    }

    let model: LibraryModel
    let kind: Kind
    let ids: Set<UUID>
    /// From a card's menu. In Unsorted, choosing a Space then goes on to the next save.
    var sorts = false
    let close: () -> Void

    @State private var search = ""
    /// The row Return chooses. The first match while searching, until the arrow keys move it.
    @State private var highlighted: Int?
    /// Those on the saves first, then the most used. Kept as it was on opening, so ticking one never moves a row.
    @State private var tags: [String]

    private static let margin: CGFloat = 10

    init(model: LibraryModel, kind: Kind, ids: Set<UUID>, sorts: Bool = false, close: @escaping () -> Void) {
        self.model = model
        self.kind = kind
        self.ids = ids
        self.sorts = sorts
        self.close = close
        _tags = State(initialValue: kind == .tags ? Self.tags(on: ids, in: model) : [])
    }

    // Looked up afresh by the keys: what the search field was last given can be a key press old.
    private var rows: [Row] { Self.rows(kind, matching: search, spaces: model.spaces, tags: tags) }
    private var current: Int? { highlighted ?? (search.isEmpty ? nil : 0) }
    private var items: [Item] { model.items.filter { ids.contains($0.id) } }

    var body: some View {
        let items = items, rows = rows, current = current
        ScrollViewReader { scroll in
            VStack(spacing: 6) {
                SomewhereSearchField(
                    kind == .spaces ? String(localized: "Find or create a space") : String(localized: "Find or create a tag"), text: $search
                )
                .onSubmit(submit)
                .onKeyPress(.downArrow) { move(by: 1, scroll) }
                .onKeyPress(.upArrow) { move(by: -1, scroll) }
                if !rows.isEmpty {
                    LibraryScrollView(floats: true) {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(rows.enumerated()), id: \.element) { index, row in
                                view(of: row, isHighlighted: index == current, items).id(row)
                            }
                        }
                        .padding(.trailing, Self.margin)
                    }
                    .frame(height: min(238, CGFloat(rows.count) * 34))
                    .padding(.trailing, -Self.margin)
                }
                Button("Done", action: close).buttonStyle(.plain).foregroundStyle(LibraryAccent.ink).padding(6)
            }
            .onChange(of: search) { highlighted = nil }
            // A new Space goes last, which can be out of view.
            .onChange(of: model.spaces.map(\.id)) { old, new in
                guard kind == .spaces, new.count > old.count, let space = model.spaces.first(where: { !old.contains($0.id) }) else { return }
                DispatchQueue.main.async { scroll.scrollTo(Row.space(space)) }
            }
        }
        .frame(width: 244).padding(Self.margin).background(SomewhereColor.bg).preferredColorScheme(.light)
    }

    static func tags(on ids: Set<UUID>, in model: LibraryModel) -> [String] {
        let theirs = Tags.counts(in: model.items.filter { ids.contains($0.id) }).map(\.name)
        let keys = Set(theirs.map(Tags.key))
        return theirs + model.tagCounts.map(\.name).filter { !keys.contains(Tags.key($0)) }
    }

    /// What there is to choose, with a new one last unless that name is taken.
    static func rows(_ kind: Kind, matching search: String, spaces: [Space], tags: [String]) -> [Row] {
        let name = kind == .tags ? Tags.normalised(search) ?? "" : search.trimmingCharacters(in: .whitespacesAndNewlines)
        let all: [(name: String, row: Row)] = switch kind {
        case .spaces: spaces.map { ($0.name, .space($0)) }
        case .tags: tags.map { ($0, .tag($0)) }
        }
        guard !name.isEmpty else { return all.map(\.row) }
        let found = all.filter { $0.name.localizedStandardContains(name) }
        guard let exact = found.firstIndex(where: { Tags.matches($0.name, name) }) else { return found.map(\.row) + [.create(name)] }
        // The one typed in full goes first, so Return chooses it.
        return [found[exact].row] + found.indices.filter { $0 != exact }.map { found[$0].row }
    }

    @ViewBuilder private func view(of row: Row, isHighlighted: Bool, _ items: [Item]) -> some View {
        let members = members(of: row, items)
        let hasAll = !items.isEmpty && members == items.count
        let some = members > 0 && !hasAll ? String(localized: "\(members) of \(items.count)") : nil
        switch row {
        case .space(let space):
            FilterRow(name: space.name, icon: space.libraryIcon, tint: space.libraryTint, selected: hasAll,
                      detail: some, disclosure: false, highlighted: isHighlighted) { choose(row) }
                .padding(.leading, space.parentID == nil ? 0 : 12)
        case .tag(let tag):
            FilterRow(name: tag, icon: .hashtagLine, selected: hasAll,
                      detail: some, disclosure: false, highlighted: isHighlighted) { choose(row) }
        case .create(let name):
            FilterRow(name: String(localized: "Create “\(name)”"), icon: .addLine, selected: false,
                      disclosure: false, highlighted: isHighlighted) { choose(row) }
        }
    }

    private func members(of row: Row, _ items: [Item]) -> Int {
        switch row {
        case .space(let space): items.count { $0.spaceIDs.contains(space.id) }
        case .tag(let tag): items.count { $0.tags.contains { Tags.matches($0, tag) } }
        case .create: 0
        }
    }

    /// One that only some of the saves have goes on the rest.
    private func choose(_ row: Row) {
        let items = items
        let hasAll = members(of: row, items) == items.count
        switch row {
        case .space(let space):
            if hasAll { model.remove(ids, fromSpace: space.id) }
            else if sorts { model.moveSelected(ids, toSpace: space.id) }
            else { model.add(ids, toSpace: space.id) }
        case .tag(let tag):
            if hasAll { model.removeTag(tag, from: ids) } else { model.addTag(tag, to: ids) }
        case .create(let name):
            if kind == .spaces {
                model.createSpace(named: name, adding: ids)
            } else {
                model.addTag(name, to: ids)
                tags.insert(name, at: 0)
            }
            search = ""
        }
    }

    private func submit() {
        let rows = rows
        if let current, rows.indices.contains(current) { choose(rows[current]) } else if search.isEmpty { close() }
    }

    private func move(by step: Int, _ scroll: ScrollViewProxy) -> KeyPress.Result {
        let rows = rows
        guard !rows.isEmpty else { return .ignored }
        let next = min(max((current ?? (step > 0 ? -1 : rows.count)) + step, 0), rows.count - 1)
        highlighted = next
        scroll.scrollTo(rows[next])
        return .handled
    }
}
