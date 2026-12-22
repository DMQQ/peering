import PeeringKit
import RemoteCore
import SwiftUI
import UIKit

extension SourcesPanel {
    /// Outlined and dashed: a place a tile could be, not one.
    func addTile(
        label: String, busy: Bool = false, disabled: Bool = false,
        height: CGFloat = packedTileHeight, action: @escaping () -> Void
    ) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(ColorPalette.ink.opacity(0.18), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                .overlay {
                    if busy {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "plus")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundStyle(disabled ? .tertiary : .secondary)
                    }
                }
                .frame(width: height * 0.75, height: height)
                .contentShape(Rectangle())
        }
        .buttonStyle(RailButtonStyle(scale: 0.94))
        .disabled(disabled || busy)
        .accessibilityLabel(busy ? String(localized: "\(label), in progress") : label)
    }

    /// A window match keeps its application's heading; a heading match keeps every window, since "Safari" asks about Safari.
    var filteredGroups: [ApplicationGroup] {
        let catalog = model.catalog
        let groups = SourceGrouping.applicationGroups(
            applications: catalog?.applications ?? [],
            windows: catalog?.windows ?? []
        )
        guard !query.isEmpty else { return groups }

        let matched: [ApplicationGroup] = groups.compactMap { group in
            if group.title.localizedStandardContains(query) { return group }
            let windows = group.windows.filter {
                $0.title.localizedStandardContains(query)
                    || ($0.subtitle?.localizedStandardContains(query) ?? false)
            }
            guard !windows.isEmpty else { return nil }
            return group.narrowing(to: windows)
        }
        return matched.isEmpty ? describedGroups(groups) : matched
    }

    /// Same grid as the running ones: a name here becomes a row above once opened, and a different arrangement would look like the entry moved rather than started.
    @ViewBuilder
    var installedGrid: some View {
        let installed = filteredInstalled
        if !installed.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                SectionLabel(String(localized: "Installed on your Mac"))
                LazyVGrid(columns: Self.installedColumns, alignment: .leading, spacing: 14) {
                    ForEach(installed) { application in
                        Button {
                            model.openApplication(application.bundleIdentifier)
                            // Stays up until the app is in view, with its icon spinning, so a slow Mac reads as working and not as a tap that was missed.
                            Task {
                                await model.untilLaunched(application.bundleIdentifier)
                                onSelect()
                            }
                        } label: {
                            VStack(spacing: 6) {
                                ApplicationIcon(
                                    data: application.iconPNGData,
                                    fallback: "app.dashed",
                                    size: installedCellWidth > 0 ? installedCellWidth - 8 : Self.iconSize,
                                    showsTile: false
                                )
                                .modifier(LaunchSpinner(
                                    isLaunching: model.isLaunching(application.bundleIdentifier),
                                    cornerRadius: (installedCellWidth > 0 ? installedCellWidth - 8 : Self.iconSize) * (11.0 / 42.0)
                                ))
                                Text(application.title)
                                    .font(.system(size: 10))
                                    .foregroundStyle(ColorPalette.ink)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.center)
                            }
                        }
                        .buttonStyle(RailButtonStyle(scale: 0.94))
                        .accessibilityLabel(application.title)
                        .frame(maxWidth: .infinity)
                        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
                            if abs(width - installedCellWidth) > 0.5 { installedCellWidth = width }
                        }
                    }
                }
                Text("Not running yet. Choosing one opens it on the Mac.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
