import PeeringKit
import SwiftUI

extension FileBrowserPanel {
    /// Two filters and an order above the rows. They scroll away with the list, so the search field stays the only fixed control.
    var arrangeBar: some View {
        HStack(spacing: 8) {
            arrangeChip(String(localized: "Today"), symbol: "clock", isOn: $arrangement.modifiedToday)
            arrangeChip(String(localized: "Over 100 MB"), symbol: "externaldrive", isOn: $arrangement.largeOnly)
            Spacer(minLength: 0)
            sortMenu
        }
        .padding(.horizontal, 16)
        .animation(.easeOut(duration: 0.15), value: arrangement)
    }

    private func arrangeChip(_ title: String, symbol: String, isOn: Binding<Bool>) -> some View {
        Button { isOn.wrappedValue.toggle() } label: {
            Label(title, systemImage: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(isOn.wrappedValue ? ColorPalette.accent : ColorPalette.ink.opacity(0.75))
                .padding(.horizontal, 12)
                .frame(height: 32)
                .background(isOn.wrappedValue ? ColorPalette.accent.opacity(0.18) : Color.white.opacity(0.07), in: Capsule())
                .fingerTarget()
        }
        .buttonStyle(RailButtonStyle(scale: 0.96))
        .accessibilityAddTraits(isOn.wrappedValue ? .isSelected : [])
    }

    private var sortMenu: some View {
        Menu {
            Picker("Sort by", selection: $arrangement.order) {
                Text("Name").tag(FolderArrangement.Order.name)
                Text("Date modified").tag(FolderArrangement.Order.modified)
                Text("Size").tag(FolderArrangement.Order.size)
                Text("Kind").tag(FolderArrangement.Order.kind)
            }
            Divider()
            Picker("Direction", selection: $arrangement.descending) {
                Text("Ascending").tag(false)
                Text("Descending").tag(true)
            }
        } label: {
            Image(systemName: "arrow.up.arrow.down")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(arrangement.order == .name && !arrangement.descending ? ColorPalette.ink.opacity(0.75) : ColorPalette.accent)
                .frame(width: 40, height: 32)
                .background(Color.white.opacity(0.07), in: Capsule())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        // A menu takes touches in its label's frame only, so ``fingerTarget()`` does nothing here: the frame is a finger's size and gives the space back.
        .padding(.vertical, -6)
        .padding(.horizontal, -2)
        .accessibilityLabel("Sort")
    }
}
