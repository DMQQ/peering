import PeeringKit
import MessageUI
import RemoteCore
import SSHCore
import SwiftUI
import UIKit

/// Side by side and to scale (a medium widget is a little over twice a small's width and the same height), derived from the width the card has.
struct HomeScreenWidgetPreview: View {
    let hostNames: [String]

    /// A medium widget is 338x158 points and a small is 158x158.
    private static let mediumToSmall: CGFloat = 2.14
    private static let gap: CGFloat = 12

    /// Seeded rather than measured on the first pass: `@State` starts at its declared value and the pair would otherwise be drawn once at the wrong size.
    @State private var smallSide: CGFloat = 94
    private static let design: CGFloat = 132

    private var primaryName: String { hostNames.first ?? String(localized: "Your Mac") }

    private var unit: CGFloat { smallSide / Self.design }

    var body: some View {
        HStack(alignment: .top, spacing: Self.gap) {
            column(String(localized: "Small")) { small }
            column(String(localized: "Medium")) { medium }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
            guard width > 0 else { return }
            smallSide = (width - Self.gap) / (1 + Self.mediumToSmall)
        }
    }

    private func column<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            content()
        }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: "desktopcomputer")
                .font(.system(size: 22 * unit))
            Spacer(minLength: 4 * unit)
            Text(primaryName)
                .font(.system(size: 15 * unit, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.72)
            statusLine
            Spacer(minLength: 6 * unit)
            capsule(fullWidth: true)
        }
        .padding(15 * unit)
        .frame(width: smallSide, height: smallSide, alignment: .leading)
        .widgetPreviewSurface(radius: 24 * unit)
    }

    private var medium: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10 * unit) {
                Image(systemName: "desktopcomputer")
                    .font(.system(size: 24 * unit))
                VStack(alignment: .leading, spacing: 2 * unit) {
                    Text(displayedNames[0])
                        .font(.system(size: 15 * unit, weight: .semibold))
                        .lineLimit(1)
                    statusLine
                }
                Spacer(minLength: 6 * unit)
                capsule(fullWidth: false)
            }
            if displayedNames.count > 1 {
                Divider().padding(.vertical, 9 * unit)
                ForEach(Array(displayedNames.dropFirst().prefix(2).enumerated()), id: \.offset) { _, name in
                    HStack(spacing: 8 * unit) {
                        Image(systemName: "desktopcomputer")
                            .font(.system(size: 13 * unit))
                        Text(name)
                            .font(.system(size: 13 * unit, weight: .medium))
                            .lineLimit(1)
                        Spacer()
                        Image(systemName: "arrow.right")
                            .font(.system(size: 10 * unit, weight: .semibold))
                            .frame(width: 24 * unit, height: 24 * unit)
                            .background(.fill.secondary, in: Circle())
                    }
                    .padding(.bottom, 5 * unit)
                }
            }
        }
        .padding(15 * unit)
        .frame(
            width: smallSide * Self.mediumToSmall,
            height: smallSide,
            alignment: .topLeading
        )
        .widgetPreviewSurface(radius: 24 * unit)
    }

    private var statusLine: some View {
        HStack(spacing: 4 * unit) {
            Image(systemName: "circle")
                .font(.system(size: 7 * unit, weight: .bold))
            Text("Last connected")
        }
        .font(.system(size: 11 * unit))
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }

    private func capsule(fullWidth: Bool) -> some View {
        Text("Connect")
            .font(.system(size: 13 * unit, weight: .semibold))
            .padding(.horizontal, 14 * unit)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: 30 * unit)
            .background(.fill.secondary, in: Capsule())
    }

    private var displayedNames: [String] {
        hostNames.isEmpty ? [String(localized: "Pair a Mac to connect")] : hostNames
    }
}

#if DEBUG
#Preview("Three paired Macs") {
    HomeScreenWidgetPreview(hostNames: [PreviewMacs.studio.name, PreviewMacs.laptop.name, PreviewMacs.office.name])
        .padding()
        .background(ColorPalette.backdrop)
}

#Preview("No names yet") {
    HomeScreenWidgetPreview(hostNames: [])
        .padding()
        .background(ColorPalette.backdrop)
}
#endif
