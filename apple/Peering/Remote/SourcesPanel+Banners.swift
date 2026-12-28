import SwiftUI

/// A small drawing of a screen: the frame the banners below are about, so the two entries show what they make rather than only name it.
private struct MiniScreen<Content: View>: View {
    var size: CGSize
    @ViewBuilder var content: Content

    var body: some View {
        content
            .frame(width: size.width, height: size.height)
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.white.opacity(0.28), lineWidth: 1.5) }
            .accessibilityHidden(true)
    }
}

/// Four windows tiled into one frame, the first with the three dots of a window's title bar.
private struct MosaicMock: View {
    private let tones: [Double] = [0.26, 0.14, 0.14, 0.22]

    var body: some View {
        MiniScreen(size: CGSize(width: 92, height: 60)) {
            VStack(spacing: 3) {
                HStack(spacing: 3) { tile(0); tile(1) }
                HStack(spacing: 3) { tile(2); tile(3) }
            }
            .padding(4)
        }
    }

    private func tile(_ index: Int) -> some View {
        RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(Color.white.opacity(tones[index]))
            .overlay(alignment: .topLeading) {
                if index == 0 {
                    HStack(spacing: 2) {
                        ForEach(0..<3, id: \.self) { _ in Circle().fill(Color.white.opacity(0.55)).frame(width: 3, height: 3) }
                    }
                    .padding(4)
                }
            }
    }
}

private struct DisplayMock: View {
    var isBusy: Bool

    var body: some View {
        VStack(spacing: 3) {
            MiniScreen(size: CGSize(width: 54, height: 36)) {
                if isBusy {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "plus").font(.system(size: 14, weight: .semibold)).foregroundStyle(ColorPalette.ink)
                }
            }
            Capsule().fill(Color.white.opacity(0.28)).frame(width: 20, height: 3)
        }
    }
}

extension SourcesPanel {
    var mosaicEntry: some View {
        Button {
            // Animated rather than assigned: this swaps three whole sections for another arrangement.
            withAnimation(Motion.settle) {
                buildingMosaic = true
                picked = []
            }
        } label: {
            HStack(spacing: 14) {
                MosaicMock()
                VStack(alignment: .leading, spacing: 3) {
                    Text("Mosaic").font(.headline)
                    Text("Pick several, and see them all at once")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: Self.bannerHeight)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(RailButtonStyle(scale: 0.98))
    }

    var addVirtualDisplayButton: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            addVirtualDisplay()
        } label: {
            VStack(spacing: 6) {
                DisplayMock(isBusy: isAddingVirtualDisplay)
                Text("Display").font(.caption.weight(.medium))
            }
            .foregroundStyle(ColorPalette.ink)
            .padding(14)
            .frame(minHeight: Self.bannerHeight)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(RailButtonStyle(scale: 0.96))
        .disabled(isAddingVirtualDisplay)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel(String(localized: "Add a virtual display"))
    }

    var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField("Display, app or window", text: $query)
                .textFieldStyle(.plain)
                .font(.body)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "Clear"))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .background(ColorPalette.surface, in: Capsule())
    }

    static let bannerHeight: CGFloat = 92
}
