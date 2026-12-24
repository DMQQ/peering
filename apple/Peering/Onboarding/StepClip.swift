import SwiftUI

/// A step's clip: once through as the page arrives, then still, with a button to see it again.
struct StepClip: View {
    let url: URL
    let isPlaying: Bool

    @State private var replay = 0
    @State private var hasEnded = false

    var body: some View {
        ClipReel(isPlaying: isPlaying, clip: url, replay: replay, fadesOut: true, onEnd: { hasEnded = true })
            .overlay(alignment: .bottomLeading) {
                if hasEnded {
                    Button {
                        hasEnded = false
                        replay += 1
                    } label: {
                        Image(systemName: "play.fill")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(ColorPalette.ink)
                            .frame(width: 44, height: 44)
                            .background(.black.opacity(0.55), in: Circle())
                    }
                    .buttonStyle(RailButtonStyle(scale: 0.9, haptic: true))
                    .accessibilityLabel(String(localized: "Play again"))
                    .padding(18)
                    .transition(.opacity)
                }
            }
            .animation(Motion.tap, value: hasEnded)
    }
}
