import SwiftUI

/// What the phone can do, shown rather than listed.
struct FeatureStripView: View {
    /// One clip moves at a time: six at once was noise, and six decoders.
    @State private var playing = "FeatureScreen"
    @State private var isHeld = false

    private static let clips = ["FeatureScreen", "FeatureApps", "FeatureTerminal", "FeatureAgents", "FeatureDesk", "FeatureControls"]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("What you can do from your iPhone")
                .font(HostDisplayFont.display(17))
                .accessibilityAddTraits(.isHeader)
            HStack(alignment: .top, spacing: 12) {
                card("FeatureScreen", "Tap, scroll and zoom the screen")
                card("FeatureApps", "Open any app")
                card("FeatureTerminal", "Use your terminal and agents")
            }
            HStack(alignment: .top, spacing: 12) {
                card("FeatureAgents", "Chat with Claude Code")
                card("FeatureDesk", "Turn it sideways")
                card("FeatureControls", "Trackpad and shortcuts")
            }
        }
        .task { await advance() }
    }

    private func advance() async {
        while !Task.isCancelled {
            do { try await Task.sleep(for: .seconds(6)) } catch { return }
            guard !isHeld else { continue }
            let next = (Self.clips.firstIndex(of: playing) ?? 0) + 1
            playing = Self.clips[next % Self.clips.count]
        }
    }

    private func card(_ clip: String, _ title: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Color.black
                .aspectRatio(4.0 / 5.0, contentMode: .fit)
                .overlay { LoopingClipView(name: clip, isActive: playing == clip) }
                .clipShape(RoundedRectangle(cornerRadius: HostPalette.panelRadius - 4, style: .continuous))
                .accessibilityHidden(true)
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
                .padding(.bottom, 2)
        }
        .padding(6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .hostPanel()
        .accessibilityElement(children: .combine)
        .onHover { isInside in
            isHeld = isInside
            if isInside { playing = clip }
        }
    }
}
