import PeeringKit
import SwiftUI

/// What the phone can do, shown rather than listed: one clip plays in the middle, its neighbours wait either side.
struct FeatureStripView: View {
    @State private var chosen = 0
    @State private var isHeld = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let features: [(clip: String, title: LocalizedStringKey)] = [
        ("FeatureScreen", "Tap, scroll and zoom the screen"),
        ("FeatureApps", "Open any app"),
        ("FeatureTerminal", "Use your terminal and agents"),
        ("FeatureAgents", "Chat with Claude Code"),
        ("FeatureDesk", "Turn it sideways"),
        ("FeatureControls", "Trackpad and shortcuts"),
    ]

    private static let cardWidth: CGFloat = 250
    private static let sideScale: CGFloat = 0.78
    private static let gap: CGFloat = 14
    private static var sideStep: CGFloat { cardWidth * (1 + sideScale) / 2 + gap }

    var body: some View {
        VStack(spacing: 14) {
            Text("What you can do from your iPhone")
                .font(HostDisplayFont.display(17))
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
            ZStack {
                ForEach(Self.features.indices, id: \.self) { card($0) }
            }
            .frame(maxWidth: .infinity)
            Text(Self.features[chosen].title)
                .font(.system(size: 14, weight: .semibold))
                .contentTransition(.opacity)
                .accessibilityHidden(true)
        }
        .padding(.top, 32)
        .animation(reduceMotion ? nil : .spring(duration: 0.45, bounce: 0.12), value: chosen)
        .onHover { isHeld = $0 }
        .task { await advance() }
    }

    private func advance() async {
        while !Task.isCancelled {
            do { try await Task.sleep(for: .seconds(6)) } catch { return }
            if !isHeld { chosen = (chosen + 1) % Self.features.count }
        }
    }

    private func card(_ index: Int) -> some View {
        let feature = Self.features[index]
        let place = CarouselPlace.offset(of: index, from: chosen, count: Self.features.count)
        let isChosen = place == 0
        return Button { chosen = index } label: {
            Color.black
                .aspectRatio(4.0 / 5.0, contentMode: .fit)
                .overlay { LoopingClipView(name: feature.clip, isActive: isChosen) }
                .clipShape(RoundedRectangle(cornerRadius: HostPalette.panelRadius - 4, style: .continuous))
                // The layer under it takes no clicks, so the whole picture has to say it does.
                .contentShape(Rectangle())
                .padding(6)
                .hostPanel()
                .frame(width: Self.cardWidth)
        }
        .buttonStyle(.plain)
        .scaleEffect(isChosen ? 1 : Self.sideScale)
        .opacity(isChosen ? 1 : abs(place) == 1 ? 0.45 : 0)
        .offset(x: CGFloat(place) * Self.sideStep)
        .zIndex(isChosen ? 1 : 0)
        .allowsHitTesting(abs(place) <= 1)
        .accessibilityHidden(abs(place) > 1)
        .accessibilityLabel(Text(feature.title))
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}
