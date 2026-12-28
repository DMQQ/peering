import PeeringKit
import SwiftUI

/// The choice offered when a session is ready: the Mac's screen, its agents and files, or a remote with no picture.
struct SessionModePicker: View {
    let modes: [SessionMode]
    let hostName: String
    let onChoose: (SessionMode) -> Void
    var onCancel: (() -> Void)?

    @AppStorage(PreferenceKeys.asksSessionModeOnConnect) private var asksOnConnect = false
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var isShort: Bool { verticalSizeClass == .compact }

    /// Side by side on a short screen, where three stacked tiles would each be a sliver. Not at the accessibility text sizes, where a third of the width breaks words.
    private var isSideBySide: Bool { isShort && !dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        // Filling the screen where everything fits, scrolling where it does not.
        ViewThatFits(in: .vertical) {
            choices
            ScrollView {
                choices.fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ColorPalette.backdrop.ignoresSafeArea())
        .navigationTitle(hostName)
        // Not large: where the choices scroll it left its room empty and drew no name.
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(ColorPalette.backdrop, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbar {
            if let onCancel {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: onCancel) { Image(systemName: "xmark") }
                        .accessibilityLabel(String(localized: "Close"))
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var choices: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Controls.toggle(
                    String(localized: "Ask every time I connect"),
                    systemImage: "square.grid.2x2",
                    isOn: $asksOnConnect
                )
                Text(String(localized: "You can change this at any time from the session menu."))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }

            let layout = isSideBySide ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(spacing: 12))
            layout {
                ForEach(modes) { mode in
                    Button { onChoose(mode) } label: { tile(mode) }
                        .buttonStyle(RailButtonStyle(scale: 0.98))
                }
            }
        }
        .frame(maxWidth: isShort ? 900 : 560)
        .padding(.horizontal, ChromeMetrics.edgeInset)
        .padding(.top, 4)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity)
    }

    /// Each tile takes an equal share of the height left under the header, so three of them fill the screen.
    private func tile(_ mode: SessionMode) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            IconTile(symbol: mode.symbol, size: isShort ? 40 : 56)
            Spacer(minLength: isShort ? 8 : 16)
            Text(mode.title)
                .font(.title2.weight(.semibold))
                .multilineTextAlignment(.leading)
            Text(mode.summary)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(6)
        .foregroundStyle(ColorPalette.ink)
        .cardSurface()
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
#Preview("Three modes, the Mac's screen first") {
    NavigationStack { SessionModePicker(modes: SessionMode.allCases, hostName: "Studio Mac", onChoose: { _ in }) }
}

#Preview("Landscape, side by side") {
    NavigationStack { SessionModePicker(modes: SessionMode.allCases, hostName: "Studio Mac", onChoose: { _ in }) }
        .previewInterfaceOrientation(.landscapeLeft)
}

#Preview("Two modes, closable") {
    NavigationStack { SessionModePicker(modes: [.screen, .remote], hostName: "Studio Mac", onChoose: { _ in }, onCancel: {}) }
}

#Preview("Long Mac name") {
    NavigationStack { SessionModePicker(modes: SessionMode.allCases, hostName: "Design Team Studio Mac Pro Upstairs", onChoose: { _ in }) }
}
#endif
