import SwiftUI

/// The draft previews alongside committed colours. Dismissing never commits a drag.
struct ColourPicker: View {
    let model: LibraryModel
    @State private var hue = 0.0326
    @State private var saturation = 0.8214
    @State private var brightness = 0.8784
    @State private var hex = "#E04C28"
    @State private var sampler = NSColorSampler()
    @State private var pending: String?
    @State private var nextPreview = ContinuousClock.now

    private static let swatches = [
        ("Red", "#D13B3B"), ("Orange", "#F28C38"), ("Yellow", "#F5CF45"), ("Green", "#4E9A47"),
        ("Teal", "#2A8C82"), ("Blue", "#447AE4"), ("Purple", "#8658CB"), ("Pink", "#E179AD"),
        ("Brown", "#97674F"), ("Black", "#26292F"), ("Grey", "#959BA6"), ("White", "#FFFFFF")
    ]

    var body: some View {
        VStack(spacing: 12) {
            plane
            spectrum
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 6) {
                ForEach(Self.swatches, id: \.1) { name, colour in
                    let selected = model.query.picks.contains(.colour(colour))
                    Button {
                        resetPreview()
                        model.query.toggle(.colour(colour))
                    } label: {
                        RoundedRectangle(cornerRadius: 5).fill(Color(hexString: colour) ?? .clear)
                            .frame(height: 28)
                            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(SomewhereColor.text.opacity(0.12)))
                            .overlay {
                                if selected {
                                    SomewhereIcon(.checkLine, size: 16).foregroundStyle(.white)
                                        .padding(2).background(SomewhereColor.brand, in: Circle())
                                }
                            }
                    }
                    .buttonStyle(.plain).help(name).accessibilityLabel(name)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            controls
            Divider()
            HStack {
                if HexColour.parse(hex) == nil {
                    Text("Enter 3 or 6 hex digits")
                } else {
                    let count = model.visibleItems.count
                    Text(count == 1 ? "1 save shown" : "\(count) saves shown")
                }
                Spacer()
                if pending != nil { Button("Reset preview", action: resetPreview).buttonStyle(.plain).foregroundStyle(LibraryAccent.ink) }
            }.font(.caption).foregroundStyle(SomewhereColor.textMuted)
        }
        // Coalesce drag events without waiting for the pointer to stop.
        .task(id: pending) {
            guard let pending else { return }
            do { try await Task.sleep(until: nextPreview, clock: .continuous) } catch { return }
            guard !Task.isCancelled else { return }
            model.previewColour = pending
            nextPreview = .now + .milliseconds(65)
        }
        .onDisappear(perform: resetPreview)
    }

    private var plane: some View {
        GeometryReader { proxy in
            let size = proxy.size
            Color(hue: hue, saturation: 1, brightness: 1)
                .overlay(LinearGradient(colors: [.white, .clear], startPoint: .leading, endPoint: .trailing))
                .overlay(LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom))
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay { handle.position(x: saturation * size.width, y: (1 - brightness) * size.height) }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                    saturation = min(1, max(0, drag.location.x / size.width))
                    brightness = min(1, max(0, 1 - drag.location.y / size.height))
                    updateHex()
                })
        }
        .frame(height: 145)
        .accessibilityElement().accessibilityLabel("Saturation and brightness").accessibilityValue(hex)
    }

    private var spectrum: some View {
        GeometryReader { proxy in
            LinearGradient(colors: (0...12).map { Color(hue: Double($0) / 12, saturation: 1, brightness: 1) },
                           startPoint: .leading, endPoint: .trailing)
                .clipShape(Capsule())
                .overlay { handle.position(x: hue * proxy.size.width, y: proxy.size.height / 2) }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                    hue = min(1, max(0, drag.location.x / proxy.size.width))
                    updateHex()
                })
        }
        .frame(height: 12)
        .accessibilityElement().accessibilityLabel("Hue")
        .accessibilityAdjustableAction { direction in
            hue = min(1, max(0, hue + (direction == .increment ? 0.01 : -0.01)))
            updateHex()
        }
    }

    private var handle: some View {
        Circle().stroke(.white, lineWidth: 2).frame(width: 14, height: 14).shadow(radius: 2)
    }

    private var controls: some View {
        let added = HexColour.parse(hex).map { model.query.picks.contains(.colour($0)) } ?? false
        return HStack(spacing: 6) {
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 3).fill(Color(hexString: hex) ?? .clear).frame(width: 14, height: 14)
                TextField("Hex color", text: Binding(get: { hex }, set: { value in
                    // Taking focus sends the same text back, which isn't a choice of colour.
                    guard value != hex else { return }
                    hex = value
                    guard let code = HexColour.parse(value), let colour = NSColor(hexString: code) else { return resetPreview() }
                    setComponents(colour)
                    pending = code
                }))
                .textFieldStyle(.plain).font(.system(size: 12, design: .monospaced)).onSubmit(commit)
            }.padding(.horizontal, 7).frame(height: 32).background(SomewhereColor.surface, in: RoundedRectangle(cornerRadius: 6))
            Button {
                sampler.show { colour in
                    guard let colour = colour?.usingColorSpace(.sRGB) else { return }
                    Task { @MainActor in
                        setComponents(colour)
                        updateHex()
                    }
                }
            } label: {
                SomewhereIcon(.eyedropperLine, size: 17).frame(width: 30, height: 32)
                    .background(SomewhereColor.surface, in: RoundedRectangle(cornerRadius: 6))
            }.buttonStyle(.plain).help("Pick a color from the screen").accessibilityLabel("Eyedropper")
            Button(action: commit) {
                Text(added ? "Added" : "+ Add color").font(.system(size: 12, weight: .semibold))
                    .frame(width: 86, height: 32).foregroundStyle(.white)
                    .background(LibraryAccent.ink, in: RoundedRectangle(cornerRadius: 6))
            }.buttonStyle(.plain).disabled(added || HexColour.parse(hex) == nil)
        }
    }

    private func resetPreview() {
        pending = nil
        model.previewColour = nil
    }

    private func commit() {
        guard let code = HexColour.parse(hex), !model.query.picks.contains(.colour(code)) else { return }
        resetPreview()
        model.query.toggle(.colour(code))
    }

    private func setComponents(_ value: NSColor) {
        guard let rgb = value.usingColorSpace(.sRGB) else { return }
        if rgb.saturationComponent > 0 { hue = rgb.hueComponent }
        saturation = rgb.saturationComponent
        brightness = rgb.brightnessComponent
    }

    private func updateHex() {
        guard let colour = NSColor(Color(hue: hue, saturation: saturation, brightness: brightness)).usingColorSpace(.sRGB) else { return }
        hex = String(format: "#%02X%02X%02X", Int((colour.redComponent * 255).rounded()),
                     Int((colour.greenComponent * 255).rounded()), Int((colour.blueComponent * 255).rounded()))
        pending = hex
    }
}
