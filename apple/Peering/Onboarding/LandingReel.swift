import PeeringKit
import SwiftUI

/// The landing's clips, one over another: swiped or picked by a dot, and dissolving into the next by itself as each nears its end.
struct LandingReel: View {
    let isPlaying: Bool
    @Binding var page: Int?
    let progress: ReelProgress

    static let pages = [
        (poster: "OnboardingLanding", clip: "Landing1"),
        (poster: "OnboardingLanding2", clip: "Landing2"),
        (poster: "OnboardingLanding3", clip: "Landing3"),
    ]

    /// How long two clips are both on screen, the old one still moving.
    private static let dissolve: TimeInterval = 0.9

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Raised each time a page comes up, so it starts from the top.
    @State private var visits = [Int](repeating: 0, count: LandingReel.pages.count)

    var body: some View {
        ZStack {
            ForEach(Self.pages.indices, id: \.self, content: footage)
            Color.clear
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 30).onEnded(swiped))
                .accessibilityHidden(true)
        }
        .clipped()
        .onChange(of: page) { _, page in
            guard let page else { return }
            visits[page] += 1
            progress.clock.reset()
        }
    }

    /// Fitted to the width and held to the top: filling the screen put the picture under the headline.
    private func footage(_ index: Int) -> some View {
        let isShown = (page ?? 0) == index
        return Image(Self.pages[index].poster)
            .resizable()
            .aspectRatio(9 / 16, contentMode: .fit)
            .overlay {
                if !reduceMotion, let url = Bundle.main.url(forResource: Self.pages[index].clip, withExtension: "mp4") {
                    clip(index, url: url)
                }
            }
            // The next one fades in on top while the last holds still under it, so the screen never dims between two.
            .opacity(isShown ? 1 : 0)
            .zIndex(isShown ? 1 : 0)
            .animation(isShown ? .easeInOut(duration: Self.dissolve) : .linear(duration: 0.01).delay(Self.dissolve), value: page)
            .accessibilityHidden(true)
    }

    private func swiped(_ drag: DragGesture.Value) {
        let across = drag.translation.width
        guard abs(across) > abs(drag.translation.height) else { return }
        page = min(max((page ?? 0) + (across < 0 ? 1 : -1), 0), Self.pages.count - 1)
    }

    private func clip(_ index: Int, url: URL) -> some View {
        ClipReel(
            isPlaying: isPlaying && page == index,
            clip: url,
            replay: visits[index],
            leadOut: Self.dissolve,
            onProgress: { if page == index { progress.clock.report($0, length: $1, at: .now) } },
            onEnd: { page = (index + 1) % Self.pages.count },
            isNext: isPlaying && index == ((page ?? 0) + 1) % Self.pages.count
        )
    }
}

/// How far the clip on show has run. Its own object, so only the dot that draws it is redrawn as it plays.
@Observable
final class ReelProgress {
    var clock = PlaybackClock()
}

/// One dot per clip, the current one drawn long and filling as its clip runs.
struct ReelDots: View {
    @Binding var page: Int?
    let progress: ReelProgress
    let moves: Bool

    var body: some View {
        HStack(spacing: 0) {
            ForEach(LandingReel.pages.indices, id: \.self) { index in
                let isShown = (page ?? 0) == index
                Button {
                    withAnimation(Motion.arrive) { page = index }
                } label: {
                    dot(isShown: isShown)
                        .frame(height: 44)
                        .padding(.horizontal, 4)
                        .contentShape(Rectangle())
                        // Takes 28 points of the page. No wider for a finger: the next dot starts where this one ends, and a swipe turns the clips too.
                        .padding(.vertical, -8)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "Video \(index + 1) of \(LandingReel.pages.count)"))
                .accessibilityAddTraits(isShown ? .isSelected : [])
            }
        }
        .animation(Motion.tap, value: page)
    }

    private func dot(isShown: Bool) -> some View {
        let width: CGFloat = isShown ? 30 : 7
        return Capsule()
            .fill(.white.opacity(0.35))
            .frame(width: width, height: 7)
            .overlay(alignment: .leading) {
                // Every frame from the clock, not each time the player speaks.
                TimelineView(.animation(paused: !isShown || !moves)) { timeline in
                    // With no clip running there is nothing to time, and the long dot is simply lit.
                    let run = moves ? progress.clock.fraction(at: timeline.date) : 1
                    Capsule()
                        .fill(.white.opacity(0.95))
                        // From the dot's own round, so it moves from the first frame.
                        .frame(width: isShown ? 7 + (width - 7) * run : 0)
                }
            }
    }
}
