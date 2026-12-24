import AppKit
import RemoteCore
import SwiftUI

extension HostStatusView {
    /// Buttons, not a source-list List: that paints every symbol in the accent colour and ignores foregroundStyle on the Label.
    var sidebar: some View {
        VStack(spacing: 0) {
            sidebarHeader
            Divider().opacity(0.45)
            VStack(spacing: 2) {
                ForEach(Array(HostSection.allCases.enumerated()), id: \.element) { index, item in
                    sidebarRow(item)
                        .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 8)
            Spacer(minLength: 0)
            if let version = updater.availableVersion {
                updateBanner(version)
                    .padding(10)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .animation(HostMotion.state, value: updater.availableVersion)
        .background(HostPalette.backdrop)
    }

    func updateBanner(_ version: String) -> some View {
        Button { updater.install() } label: {
            HStack(spacing: 9) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(HostPalette.accent)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Update available")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(HostPalette.ink)
                    Text(updater.readyToInstall ? String(localized: "Version \(version). Click to restart and update.") : String(localized: "Version \(version). Click to install."))
                        .font(.caption)
                        .foregroundStyle(HostPalette.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .background(
                HostPalette.accent.opacity(0.16),
                in: RoundedRectangle(cornerRadius: HostPalette.controlRadius, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: HostPalette.controlRadius, style: .continuous)
                    .strokeBorder(HostPalette.accent.opacity(0.4))
            )
            .contentShape(RoundedRectangle(cornerRadius: HostPalette.controlRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!updater.canInstall)
    }

    /// Selection is a fill rather than a tint, as on the phone: a coloured glyph is hard to find at arm length.
    func sidebarRow(_ item: HostSection) -> some View {
        let isSelected = section == item
        return Button {
            withAnimation(HostMotion.state) { section = item }
        } label: {
            HStack(spacing: 9) {
                Image(systemName: item.symbol)
                    .font(.system(size: 13, weight: .medium))
                    .frame(width: 18)
                Text(item.title)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                Spacer(minLength: 0)
            }
            .foregroundStyle(isSelected ? HostPalette.ink : HostPalette.muted)
            .padding(.horizontal, 9)
            .frame(height: 32)
            .background(
                isSelected
                    ? AnyShapeStyle(HostPalette.accent)
                    : AnyShapeStyle(hoveredSection == item ? HostPalette.raised : .clear),
                in: RoundedRectangle(cornerRadius: HostPalette.controlRadius, style: .continuous)
            )
            .contentShape(RoundedRectangle(cornerRadius: HostPalette.controlRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in hoveredSection = hovering ? item : nil }
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    /// The app icon rather than an SF Symbol, to match the Dock; the state is the sentence below.
    var sidebarHeader: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable()
                    .frame(width: 38, height: 38)
                    .shadow(color: Color.black.opacity(0.16), radius: 7, y: 3)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 1) {
                    Text("Peering for Mac")
                        .font(HostDisplayFont.display(16))
                        .tracking(-0.5)
                    Text(model.deviceName)
                        .font(.caption)
                        .foregroundStyle(HostPalette.muted)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
    }

    // MARK: - Detail

}
