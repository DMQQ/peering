import PeeringKit
import SwiftUI

/// A tab bar as Terminal and Safari draw one, shared by the session strip and both terminal screens: tabs share the width of one rounded track, and scroll once they would get too narrow.
/// The accessory is outside the scroller on purpose: pinned, it stays in the same place however long the row gets.
struct TabStrip<Item: Identifiable, Tab: View, Accessory: View>: View {
    let items: [Item]
    let selection: Item.ID?

    /// What is drawn behind the row. The session strip floats over the picture and asks for frosted glass, hence a ``ShapeStyle`` (a material) and not a `Color`.
    var fill: AnyShapeStyle = AnyShapeStyle(Color.clear)
    /// Glass in place of `fill`, for a strip that content scrolls under.
    var isGlass = false

    @ViewBuilder let tab: (Item, _ isSelected: Bool) -> Tab

    @ViewBuilder let accessory: () -> Accessory

    @State private var trackWidth: CGFloat = 0

    private static var minimumTabWidth: CGFloat { 116 }

    private var tabWidth: CGFloat {
        max(Self.minimumTabWidth, trackWidth / CGFloat(max(items.count, 1)))
    }

    var body: some View {
        HStack(spacing: 0) {
            ScrollViewReader { reader in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 0) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                            tab(item, item.id == selection)
                                .frame(width: tabWidth)
                                .overlay(alignment: .leading) { separator(before: index) }
                                .id(item.id)
                        }
                    }
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { trackWidth = $0 }
                .background(Color.white.opacity(0.07), in: Self.track)
                .clipShape(Self.track)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .onChange(of: selection) { _, id in
                    guard let id else { return }
                    withAnimation(Motion.settle) { reader.scrollTo(id, anchor: .center) }
                }
                // On arrival too, or a selected tab past the edge stays hidden.
                .onAppear {
                    guard let selection else { return }
                    reader.scrollTo(selection, anchor: .center)
                }
            }

            accessory()
        }
        // Behind the tabs, not among them: inside the scrolled stack the seam slid along with the tabs.
        // One layer holding both, because a second `.background` goes behind the first.
        .background {
            ZStack(alignment: .bottom) {
                if isGlass {
                    Color.clear.glassSurface(in: Rectangle()).ignoresSafeArea(edges: .top)
                } else {
                    Rectangle().fill(fill)
                }
                hairline
            }
        }
    }

    private static var track: RoundedRectangle { RoundedRectangle(cornerRadius: 11, style: .continuous) }

    /// Between two plain tabs only: the selected one is already set apart by its fill.
    @ViewBuilder
    private func separator(before index: Int) -> some View {
        if index > 0, items[index].id != selection, items[index - 1].id != selection {
            Rectangle()
                .fill(Color.white.opacity(0.14))
                .frame(width: 1, height: 16)
        }
    }

    private var hairline: some View {
        Rectangle()
            .fill(Color.white.opacity(0.08))
            .frame(height: 1)
    }
}

/// One tab, separate from ``TabStrip`` so call sites can hang renames and menus on it.
struct TabChip<Mark: View, Name: View>: View {
    let isSelected: Bool
    let onSelect: () -> Void

    /// `nil` draws no cross at all, not a greyed or hidden one.
    let onClose: (() -> Void)?
    let closeLabel: String

    @ViewBuilder var mark: () -> Mark
    @ViewBuilder var name: () -> Name

    /// Fixed so names do not shuffle as a `ProgressView`, `xmark` and letter change width.
    private static var markWidth: CGFloat { 14 }

    private static var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 11, style: .continuous) }

    var body: some View {
        HStack(spacing: 6) {
            mark()
                .frame(width: Self.markWidth)
            name()
        }
        // Equal room on both sides, so the name stays centred whether or not the cross is showing.
        .padding(.horizontal, 26)
        .frame(maxWidth: .infinity)
        .frame(height: 32)
        .overlay(alignment: .leading) {
            if isSelected, let onClose {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 26, height: 32)
                        .fingerTarget()
                }
                .buttonStyle(.plain)
                .accessibilityLabel(closeLabel)
            }
        }
        .background(isSelected ? Color.white.opacity(0.17) : Color.clear, in: Self.shape)
        .contentShape(Rectangle())
        .onTapGesture(perform: onSelect)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(.default, onSelect)
    }
}

/// Monospaced because most names are commands; one font keeps all three strips the same width and height.
struct TabName: View {
    let text: String
    let isSelected: Bool
    let colour: Color

    var body: some View {
        Text(text)
            .font(.system(size: 12.5, weight: isSelected ? .semibold : .regular, design: .monospaced))
            .foregroundStyle(colour)
            .lineLimit(1)
            .truncationMode(.tail)
    }
}

#if DEBUG
private struct PreviewTab: Identifiable {
    let id: String
    let name: String
}

#Preview("Three tabs, middle one selected") {
    let tabs = [
        PreviewTab(id: "shell", name: "zsh"),
        PreviewTab(id: "chat", name: "claude"),
        PreviewTab(id: "office", name: PreviewMacs.office.name),
    ]
    TabStrip(items: tabs, selection: "chat") { tab, isSelected in
        TabChip(isSelected: isSelected, onSelect: {}, onClose: {}, closeLabel: "End \(tab.name)") {
            Circle().fill(.green).frame(width: 6, height: 6)
        } name: {
            TabName(text: tab.name, isSelected: isSelected, colour: ColorPalette.ink)
        }
    } accessory: {
        Image(systemName: "plus")
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
    }
    .frame(width: 360)
    .background(ColorPalette.backdrop)
}

#Preview("Long names, nothing selected") {
    let tabs = [
        PreviewTab(id: "one", name: "npm run build, release, verbose"),
        PreviewTab(id: "two", name: "tail -f /var/log/system.log"),
    ]
    TabStrip(items: tabs, selection: nil) { tab, isSelected in
        TabChip(isSelected: isSelected, onSelect: {}, onClose: nil, closeLabel: tab.name) {
            Circle().fill(.clear).frame(width: 6, height: 6)
        } name: {
            TabName(text: tab.name, isSelected: isSelected, colour: ColorPalette.ink)
        }
    } accessory: {
        EmptyView()
    }
    .frame(width: 360)
    .background(ColorPalette.backdrop)
}
#endif
