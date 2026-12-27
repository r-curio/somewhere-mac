import SwiftUI

/// The filters to choose from. One that is on has a check, and choosing it again takes it off.
struct FilterMenu: View {
    @Bindable var model: LibraryModel

    @State private var isPickingColour = false

    var body: some View {
        ToolbarMenu(label: String(localized: "Filter"), icon: .filter2Line) {
            ForEach(LibraryQuery.Filter.allCases.filter(isUseful), id: \.self) { filter in
                switch filter {
                case .inbox: Toggle(filter.name, isOn: $model.query.inboxOnly)
                case .colour: Button(filter.name) { isPickingColour = true }
                default: Menu(filter.name) { choices(for: filter) }
                }
            }
        }
        .popover(isPresented: $isPickingColour, arrowEdge: .bottom) {
            ColourPicker { hex in
                isPickingColour = false
                model.query.colour = hex
            }
        }
    }

    /// Leaves out filters with nothing to choose, and ones that repeat the open place.
    private func isUseful(_ filter: LibraryQuery.Filter) -> Bool {
        switch filter {
        case .space: !model.spaces.isEmpty
        case .tag: !model.usedTags.isEmpty
        case .source: !model.usedApps.isEmpty || !model.usedSites.isEmpty
        case .inbox: model.section != .inbox && model.section != .trash
        case .type, .date, .colour, .orientation, .size: true
        }
    }

    @ViewBuilder private func choices(for filter: LibraryQuery.Filter) -> some View {
        switch filter {
        case .type:
            ForEach(model.usedTypes, id: \.self) { type in
                Toggle(isOn: isOn(\.type, type)) { Label(type.name, icon: type.symbol) }
            }
        case .space:
            ForEach(model.spaces) { space in
                Toggle(space.name, isOn: Binding { model.query.spaceIDs == [space.id] } set: { model.query.spaceIDs = $0 ? [space.id] : [] })
            }
        case .tag:
            ForEach(model.usedTags, id: \.self) { tag in
                Toggle(tag, isOn: isOn(\.tag, tag))
            }
        case .source:
            Section {
                ForEach(model.usedApps, id: \.self) { app in
                    Toggle(app, isOn: isOn(\.source, .app(app)))
                }
            }
            Section {
                ForEach(model.usedSites, id: \.self) { site in
                    Toggle(site, isOn: isOn(\.source, .site(site)))
                }
            }
        case .date:
            ForEach(LibraryQuery.DateRange.allCases, id: \.self) { range in
                Toggle(range.name, isOn: isOn(\.date, range))
            }
        case .orientation:
            ForEach(LibraryQuery.Orientation.allCases, id: \.self) { orientation in
                Toggle(isOn: isOn(\.orientation, orientation)) { Label(orientation.name, icon: orientation.symbol) }
            }
        case .size:
            ForEach(LibraryQuery.SizeRange.allCases, id: \.self) { size in
                Toggle(size.name, isOn: isOn(\.size, size))
            }
        case .colour, .inbox:
            EmptyView()
        }
    }

    private func isOn<Value: Equatable>(_ filter: WritableKeyPath<LibraryQuery, Value?>, _ value: Value) -> Binding<Bool> {
        Binding { model.query[keyPath: filter] == value } set: { model.query[keyPath: filter] = $0 ? value : nil }
    }
}

/// The filters that are on, in a row under the toolbar. Clicking one takes it off.
struct ActiveFilters: View {
    let model: LibraryModel

    var body: some View {
        FlowLayout {
            ForEach(LibraryQuery.Filter.allCases.filter(model.query.has), id: \.self) { filter in
                SomewhereFilterChip(model.name(of: filter)) {
                    model.query.clear(filter)
                } icon: {
                    // The other names say enough by themselves.
                    if filter == .colour {
                        SomewhereSwatch(colour: Color(hexString: model.query.colour) ?? SomewhereColor.surface, size: SomewhereIconSize.small)
                    }
                }
                .transition(.somewhereGrow())
            }
        }
        .animatesLayout(with: LibraryQuery.Filter.allCases.filter(model.query.has))
    }
}

// MARK: - Names and icons

extension LibraryQuery.Filter {
    var name: String {
        switch self {
        case .type: String(localized: "Type")
        case .space: String(localized: "Space")
        case .tag: String(localized: "Tag")
        case .source: String(localized: "Source")
        case .date: String(localized: "Date")
        case .colour: String(localized: "Colour")
        case .orientation: String(localized: "Shape")
        case .size: String(localized: "Size")
        case .inbox: String(localized: "Unsorted")
        }
    }
}

extension LibraryModel {
    /// What a filter is set to, for its chip.
    func name(of filter: LibraryQuery.Filter) -> String {
        switch filter {
        case .type: query.type?.name ?? ""
        case .space: spaces.filter { query.spaceIDs.contains($0.id) }.map(\.name).formatted(.list(type: .or))
        case .tag: query.tag ?? ""
        case .source: query.source?.name ?? ""
        case .date: query.date?.name ?? ""
        case .colour: query.colour ?? ""
        case .orientation: query.orientation?.name ?? ""
        case .size: query.size?.name ?? ""
        case .inbox: filter.name
        }
    }
}

extension ItemType {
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
