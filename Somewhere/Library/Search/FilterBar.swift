import SwiftUI

private typealias FilterGroup = LibraryQuery.Filter
private typealias Pick = LibraryQuery.Pick

/// Each button owns its popover so it stays anchored as the grid and inspector resize.
struct FilterBar: View {
    let model: LibraryModel

    @State private var compact = false

    var body: some View {
        HStack(spacing: 5) {
            ForEach(FilterGroup.quick, id: \.self) { group in
                FilterButton(model: model, group: group, compact: compact)
            }
            FilterButton(model: model, group: nil, compact: compact)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: Bool.self) { $0.size.width < 435 } action: { compact = $0 }
    }
}

private struct FilterButton: View {
    let model: LibraryModel
    let group: FilterGroup?
    let compact: Bool
    @State private var open = false
    @State private var hovered = false

    var body: some View {
        let count = model.query.picks.count { pick in
            group.map { $0 == pick.filter } ?? !FilterGroup.quick.contains(pick.filter)
        }
        let name = group?.name ?? String(localized: "Add filter")
        Button { open.toggle() } label: {
            HStack(spacing: 6) {
                SomewhereIcon(group?.icon ?? .addLine, size: 17)
                if !compact { Text(name).font(.system(size: 13, weight: .medium)).lineLimit(1) }
                if count > 0 {
                    Text(count, format: .number).font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 4).background(LibraryAccent.wash, in: RoundedRectangle(cornerRadius: 4))
                }
            }
            .foregroundStyle(open || count > 0 ? LibraryAccent.ink : SomewhereColor.textMuted)
            .padding(.horizontal, compact ? 5 : 10).frame(height: 31)
            .background(open ? LibraryAccent.wash : hovered ? SomewhereColor.surface : .clear, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .accessibilityLabel(name)
        .accessibilityValue(count.formatted())
        .help(name)
        .popover(isPresented: $open, arrowEdge: .bottom) {
            FilterPopup(model: model, root: group)
                .background(SomewhereColor.bg)
                .preferredColorScheme(.light)
        }
    }
}

private struct FilterPopup: View {
    /// Lists reach across it on the right, so their scrollbar stays clear of the counts.
    static let margin: CGFloat = 9

    let model: LibraryModel
    let root: FilterGroup?
    @State private var nested: FilterGroup?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let group = root ?? nested {
                if root == nil {
                    Button { nested = nil } label: {
                        HStack {
                            SomewhereIcon(.leftLine, size: 16)
                            Text(group.name).fontWeight(.semibold)
                        }.padding(7)
                    }.buttonStyle(.plain)
                }
                if group == .colour {
                    ColourPicker(model: model)
                } else {
                    FilterOptions(model: model, group: group, counts: model.filterCounts(group))
                        .id(group)
                }
                if model.query.has(group) {
                    Divider()
                    HStack {
                        Button("Clear") { model.query.clear(group) }
                        Spacer()
                        Button("Done") { dismiss() }.fontWeight(.semibold)
                    }
                    .buttonStyle(.plain).foregroundStyle(LibraryAccent.ink).padding(6)
                }
            } else {
                ForEach(FilterGroup.allCases.filter { !FilterGroup.quick.contains($0) }, id: \.self) { group in
                    FilterRow(name: group.name, icon: group.icon, selected: model.query.has(group)) { nested = group }
                }
            }
        }
        .frame(width: root == .tag ? 292 : root == .colour ? 250 : 228)
        .padding(Self.margin)
        .foregroundStyle(SomewhereColor.text)
    }
}

private struct FilterOptions: View {
    let model: LibraryModel
    let group: FilterGroup
    let counts: [Pick: Int]
    @State private var search = ""

    private var choices: [Pick] {
        switch group {
        case .type: model.usedTypes.map(Pick.type)
        case .tag: model.usedTags.sorted { $0.localizedStandardCompare($1) == .orderedAscending }.map(Pick.tag)
        case .space: model.spaces.map { .space($0.id) }
        case .date: LibraryQuery.DateRange.allCases.map(Pick.date)
        case .source: model.usedApps.map { .source(.app($0)) } + model.usedSites.map { .source(.site($0)) }
        case .status: LibraryQuery.Status.allCases.map(Pick.status)
        case .has: LibraryQuery.Attribute.allCases.map(Pick.has)
        case .orientation: LibraryQuery.Orientation.allCases.map(Pick.orientation)
        case .size: LibraryQuery.SizeRange.allCases.map(Pick.size)
        case .colour: []
        }
    }

    var body: some View {
        let options = choices.filter { search.isEmpty || model.label(for: $0).localizedStandardContains(search) }
        if [.tag, .space, .source].contains(group) {
            SomewhereSearchField(String(localized: "Search \(group.name)"), text: $search)
                .onSubmit { if let first = options.first { model.query.toggle(first) } }
        }
        if options.isEmpty {
            Text("No options found").foregroundStyle(SomewhereColor.textMuted).padding()
        } else if group == .tag {
            let letters = Dictionary(grouping: options) { model.label(for: $0).prefix(1).uppercased() }
            LibraryScrollView(floats: true) {
                LazyVStack(alignment: .leading, spacing: 6) {
                    ForEach(letters.keys.sorted(), id: \.self) { letter in
                        Text(letter).font(.caption.weight(.medium)).foregroundStyle(SomewhereColor.textMuted).padding(.top, 6)
                        FlowLayout(spacing: 6) {
                            ForEach(letters[letter] ?? [], id: \.self) { row($0) }
                        }
                    }
                }.padding(.horizontal, 4).padding(.trailing, FilterPopup.margin)
            }
            .frame(height: min(320, CGFloat(options.count + letters.count) * 34))
            .padding(.trailing, -FilterPopup.margin)
        } else {
            LibraryScrollView(floats: true) {
                LazyVStack(spacing: 0) {
                    ForEach(options, id: \.self) { row($0) }
                }.padding(.trailing, FilterPopup.margin)
            }
            .frame(height: min(306, CGFloat(options.count) * 34))
            .padding(.trailing, -FilterPopup.margin)
        }
    }

    private func row(_ pick: Pick) -> some View {
        let key: Pick = if case .tag(let tag) = pick { .tag(Tags.key(tag)) } else { pick }
        return FilterRow(name: model.label(for: pick), icon: model.symbol(for: pick), tint: model.tint(for: pick),
                         selected: model.query.picks.contains(pick), count: counts[key, default: 0], compact: group == .tag) {
            model.query.toggle(pick)
        }
    }
}

struct FilterRow: View {
    let name: String
    let icon: SomewhereIconName
    var tint: Color?
    let selected: Bool
    var count: Int?
    /// Quiet words at the end, such as "2 of 5".
    var detail: String?
    var compact = false
    var disclosure = true
    /// Where the arrow keys are.
    var highlighted = false
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: compact ? 4 : 8) {
                SomewhereIcon(icon, size: compact ? 14 : 16)
                    .foregroundStyle(tint ?? (selected ? LibraryAccent.ink : SomewhereColor.textMuted))
                Text(name).lineLimit(1)
                if !compact { Spacer(minLength: 4) }
                if let count {
                    Text(count, format: .number).font(.caption).monospacedDigit().foregroundStyle(SomewhereColor.textMuted)
                }
                if let detail { Text(detail).font(.caption).monospacedDigit().foregroundStyle(SomewhereColor.textMuted) }
                if selected { SomewhereIcon(.checkLine, size: 14) }
                if count == nil && disclosure { SomewhereIcon(.rightLine, size: 14) }
            }
            .font(.system(size: 13, weight: selected ? .medium : .regular))
            .foregroundStyle(selected ? LibraryAccent.ink : SomewhereColor.text)
            .padding(.horizontal, 8).frame(height: compact ? 28 : 34)
            .background(selected ? LibraryAccent.wash : hovered || highlighted ? SomewhereColor.ring : compact ? SomewhereColor.surface : .clear,
                        in: RoundedRectangle(cornerRadius: 6))
            // A ticked row is filled already.
            .overlay { if highlighted && selected { RoundedRectangle(cornerRadius: 6).strokeBorder(LibraryAccent.ink) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { hovered = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(name)
    }
}

struct ActiveFilters: View {
    let model: LibraryModel

    var body: some View {
        ViewThatFits(in: .vertical) {
            chips.fixedSize(horizontal: false, vertical: true)
            ScrollView { chips }
        }.frame(maxHeight: 100, alignment: .topLeading).fixedSize(horizontal: false, vertical: true)
    }

    private var chips: some View {
        FlowLayout(spacing: 6) {
            ForEach(model.query.picks, id: \.self) { pick in
                SomewhereFilterChip(model.label(for: pick)) {
                    model.query.toggle(pick)
                } icon: {
                    if case .colour(let hex) = pick {
                        Circle().fill(Color(hexString: hex) ?? .clear)
                            .overlay(Circle().strokeBorder(SomewhereColor.ring, lineWidth: 1))
                            .frame(width: 13, height: 13)
                    } else {
                        SomewhereIcon(model.symbol(for: pick), size: 14)
                            .foregroundStyle(model.tint(for: pick) ?? LibraryAccent.ink)
                    }
                }
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension LibraryQuery.Filter {
    static let quick: [Self] = [.type, .tag, .colour, .space]

    var name: String {
        switch self {
        case .type: String(localized: "Type")
        case .space: String(localized: "Spaces")
        case .tag: String(localized: "Tags")
        case .source: String(localized: "Source")
        case .date: String(localized: "Date saved")
        case .colour: String(localized: "Color")
        case .orientation: String(localized: "Shape")
        case .size: String(localized: "Size")
        case .status: String(localized: "Status")
        case .has: String(localized: "Has")
        }
    }

    var icon: SomewhereIconName {
        switch self {
        case .type: .gridLine
        case .space: .folderLine
        case .tag: .hashtagLine
        case .source: .world2Line
        case .date: .timeLine
        case .colour: .palette2Line
        case .orientation: .rectangleLine
        case .size: .fullscreenLine
        case .status: .starLine
        case .has: .listCheckLine
        }
    }
}

extension LibraryQuery.Status {
    var name: String {
        switch self {
        case .unstarred: String(localized: "Unstarred")
        case .filed: String(localized: "In a space")
        case .sortedByAI: String(localized: "Sorted by AI")
        case .favorite: String(localized: "Favorite")
        case .unsorted: String(localized: "Unsorted")
        }
    }
}

extension LibraryModel {
    func label(for pick: LibraryQuery.Pick) -> String {
        switch pick {
        case .type(let type): type.filterLabel
        case .space(let id): spaces.first { $0.id == id }?.name ?? ""
        case .tag(let name), .colour(let name): name
        case .source(let source): source.name
        case .date(let date): date.name
        case .orientation(let shape): shape.name
        case .size(let size): size.name
        case .status(let status): status.name
        case .has(.tags): String(localized: "Tags")
        case .has(.note): String(localized: "Notes")
        case .has(.link): String(localized: "Source link")
        case .has(.palette): String(localized: "Color palette")
        }
    }

    func symbol(for pick: LibraryQuery.Pick) -> SomewhereIconName {
        switch pick {
        case .type(let type): type.symbol
        case .space(let id): spaces.first { $0.id == id }?.libraryIcon ?? .folderLine
        case .orientation(let shape): shape.symbol
        case .source(.app): .computerLine
        case .status(.unstarred): .starLine
        case .status(.filed): .folderLine
        case .status(.sortedByAI): .sparklesLine
        case .status(.favorite): .starFill
        case .status(.unsorted): .inboxLine
        case .has(.tags): .hashtagLine
        case .has(.note): .textLine
        case .has(.link): .linkLine
        case .has(.palette): .palette2Line
        default: pick.filter.icon
        }
    }

    func tint(for pick: LibraryQuery.Pick) -> Color? {
        guard case .space(let id) = pick else { return nil }
        return spaces.first { $0.id == id }?.libraryTint
    }
}

extension Space {
    var libraryIcon: SomewhereIconName { shownIcon == SpaceIcon.standard ? .folderLine : shownIcon }
    var libraryTint: Color? { shownColour.map { SomewhereTheme.daylight.space($0).color } }
}

extension ItemType {
    var filterLabel: String {
        switch self {
        case .image: String(localized: "Images")
        case .screenshot: String(localized: "Screenshots")
        case .gif: String(localized: "GIFs")
        case .video: String(localized: "Videos")
        case .pdf: String(localized: "PDFs")
        case .link: String(localized: "Links")
        case .quote: String(localized: "Quotes")
        case .note: String(localized: "Notes")
        case .colour: String(localized: "Colors")
        case .post: String(localized: "Posts")
        }
    }

    var name: String {
        switch self {
        case .image: String(localized: "Image")
        case .screenshot: String(localized: "Screenshot")
        case .gif: String(localized: "GIF")
        case .video: String(localized: "Video")
        case .pdf: String(localized: "PDF")
        case .link: String(localized: "Link")
        case .quote: String(localized: "Quote")
        case .note: String(localized: "Note")
        case .colour: String(localized: "Colour")
        case .post: String(localized: "Post")
        }
    }

    var symbol: SomewhereIconName {
        switch self {
        case .image: .picLine
        case .screenshot: .screenshotLine
        case .gif: .filmLine
        case .video: .videoLine
        case .pdf: .pdfLine
        case .link: .linkLine
        case .quote: .quoteLeftLine
        case .note: .documentLine
        case .colour: .palette2Line
        case .post: .chat3Line
        }
    }
}

extension LibraryQuery.DateRange {
    var name: String {
        switch self {
        case .today: String(localized: "Today")
        case .week: String(localized: "Past week")
        case .month: String(localized: "Past month")
        case .year: String(localized: "Past year")
        }
    }
}

extension LibraryQuery.Orientation {
    var name: String {
        switch self {
        case .landscape: String(localized: "Landscape")
        case .portrait: String(localized: "Portrait")
        case .square: String(localized: "Square")
        }
    }

    var symbol: SomewhereIconName {
        switch self {
        case .landscape: .rectangleLine
        case .portrait: .rectangleVerticalLine
        case .square: .squareLine
        }
    }
}

extension LibraryQuery.SizeRange {
    var name: String {
        switch self {
        case .small: String(localized: "Small")
        case .medium: String(localized: "Medium")
        case .large: String(localized: "Large")
        }
    }
}
