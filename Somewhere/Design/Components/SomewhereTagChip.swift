import SwiftUI

/// A tag or Space: white with an outline, a small grey mark, then the name. While the pointer is over
/// one that can be removed, a cross fades in over the end of the name, so nothing moves. In the inspector
/// the cross is always there, after the name.
struct SomewhereTagChip: View {
    enum Mark {
        case hash, folder
        /// Sparkles in place of its icon when AI put the save there.
        case space(Space, byAI: Bool = false)
    }

    let name: String
    var mark: Mark = .hash
    var size: SomewhereControlSize = .small
    /// The key that does what clicking it does.
    var keyHint: String?
    var alwaysShowsRemove = false
    var onRemove: (() -> Void)?

    @State private var isHovered = false

    init(_ name: String, mark: Mark = .hash, size: SomewhereControlSize = .small, keyHint: String? = nil, alwaysShowsRemove: Bool = false, onRemove: (() -> Void)? = nil) {
        self.name = name
        self.mark = mark
        self.size = size
        self.keyHint = keyHint
        self.alwaysShowsRemove = alwaysShowsRemove
        self.onRemove = onRemove
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: SomewhereRadius.sm, style: .continuous)
        let hasRemoveInRow = alwaysShowsRemove && onRemove != nil
        let showsRemove = isHovered && onRemove != nil
        HStack(spacing: SomewhereChipSize.gap) {
            Group {
                switch mark {
                case .hash: Text(verbatim: "#").somewhereText(SomewhereTextStyle.key.weight(.medium))
                case .space(let space, let byAI):
                    SomewhereIcon(byAI ? .sparklesLine : space.libraryIcon, size: SomewhereIconSize.small)
                        .foregroundStyle(space.libraryTint ?? SomewhereColor.chipMark)
                case .folder: SomewhereIcon(.folderLine, size: SomewhereIconSize.small)
                }
            }
            .foregroundStyle(SomewhereColor.chipMark)
            Text(name)
                .somewhereText(SomewhereTextStyle.key.weight(.medium))
                .foregroundStyle(SomewhereColor.text)
                .lineLimit(1)
            if let keyHint {
                Text(keyHint)
                    .somewhereText(.key)
                    .foregroundStyle(SomewhereColor.textMuted)
                    .modifier(KeyCap(fill: SomewhereColor.surface))
            }
            if hasRemoveInRow, let onRemove {
                Button(action: onRemove) {
                    SomewhereIcon(.closeLine, size: SomewhereIconSize.small)
                        .foregroundStyle(isHovered ? SomewhereColor.text : SomewhereColor.textMuted)
                        .padding(.leading, SomewhereSpacing.s1)
                        .padding(.trailing, SomewhereSpacing.s2)
                        .frame(maxHeight: .infinity)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.somewhereIconPress)
            }
        }
        .padding(.leading, SomewhereChipSize.padding)
        .padding(.trailing, hasRemoveInRow ? .zero : keyHint == nil ? SomewhereChipSize.padding : SomewhereSpacing.s1)
        .frame(height: size.height)
        .background(SomewhereColor.bg)
        .overlay(alignment: .trailing) {
            if let onRemove, !hasRemoveInRow {
                removeButton(onRemove)
                    .opacity(showsRemove ? 1 : 0)
                    .allowsHitTesting(showsRemove)
            }
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(showsRemove ? SomewhereColor.iconOff : SomewhereColor.borderStrong, lineWidth: SomewhereStroke.hairline))
        .contentShape(shape)
        .onHover { isHovered = $0 }
        .animation(.somewhereQuick, value: showsRemove)
        .help(description)
        // The cross may only be drawn under the pointer, so VoiceOver gets removing as an action.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(description)
        .accessibilityActions {
            if let onRemove { Button("Remove \(name)", action: onRemove) }
        }
    }

    private var description: String {
        if case .space(_, byAI: true) = mark { String(localized: "\(name), sorted by AI") } else { name }
    }

    private func removeButton(_ remove: @escaping () -> Void) -> some View {
        Button(action: remove) {
            SomewhereIcon(.closeLine, size: SomewhereIconSize.small)
                .foregroundStyle(SomewhereColor.textMuted)
                .padding(.horizontal, SomewhereSpacing.s2)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.somewhereIconPress)
        .frame(width: SomewhereChipSize.fade, alignment: .trailing)
        .background(
            LinearGradient(
                colors: [SomewhereColor.bg.opacity(.zero), SomewhereColor.bg, SomewhereColor.bg],
                startPoint: .leading, endPoint: .trailing
            )
            .allowsHitTesting(false)
        )
    }
}
