import SwiftUI

/// A tag or Space: white with an outline, a small grey mark, then the name. While the pointer is over
/// one that can be removed, a cross fades in over the end of the name, so nothing moves.
struct SomewhereTagChip: View {
    enum Mark {
        case hash, folder, space(Space)
    }

    let name: String
    var mark: Mark = .hash
    var size: SomewhereControlSize = .small
    var onRemove: (() -> Void)?

    @State private var isHovered = false

    init(_ name: String, mark: Mark = .hash, size: SomewhereControlSize = .small, onRemove: (() -> Void)? = nil) {
        self.name = name
        self.mark = mark
        self.size = size
        self.onRemove = onRemove
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: SomewhereRadius.sm, style: .continuous)
        let showsRemove = isHovered && onRemove != nil
        HStack(spacing: SomewhereChipSize.gap) {
            Group {
                switch mark {
                case .hash: Text(verbatim: "#").somewhereText(SomewhereTextStyle.key.weight(.medium))
                case .space(let space):
                    SomewhereIcon(space.libraryIcon, size: SomewhereIconSize.small)
                        .foregroundStyle(space.libraryTint ?? SomewhereColor.chipMark)
                case .folder: SomewhereIcon(.folderLine, size: SomewhereIconSize.small)
                }
            }
            .foregroundStyle(SomewhereColor.chipMark)
            Text(name)
                .somewhereText(SomewhereTextStyle.key.weight(.medium))
                .foregroundStyle(SomewhereColor.text)
                .lineLimit(1)
        }
        .padding(.horizontal, SomewhereChipSize.padding)
        .frame(height: size.height)
        .background(SomewhereColor.bg)
        .overlay(alignment: .trailing) {
            if let onRemove {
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
        .help(name)
        // The cross is only drawn under the pointer, so VoiceOver gets removing as an action.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityActions {
            if let onRemove { Button("Remove \(name)", action: onRemove) }
        }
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
