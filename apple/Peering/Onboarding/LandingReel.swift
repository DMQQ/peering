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
    /// Where the finger has the reel, in pages. The pictures are drawn from this rather than slid.
    @State private var position: Double = 0

    var body: some View {
        ZStack {
            ForEach(Self.pages.indices, id: \.self, content: footage)
            swipeSurface
        }
        .clipped()
        .onChange(of: page) { _, page in
            guard let page else { return }
            visits[page] += 1
            progress.clock.reset()
        }
    }

    /// Nothing to see: it pages under the finger, and the pictures behind it follow by dissolving.
    private var swipeSurface: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 0) {
                ForEach(Self.pages.indices, id: \.self) { index in
                    Color.clear
                        .containerRelativeFrame([.horizontal, .vertical])
                        .id(index)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $page)
        .scrollIndicators(.hidden)
        .onScrollGeometryChange(for: Double.self) { geometry in
            geometry.containerSize.width > 0 ? geometry.contentOffset.x / geometry.containerSize.width : 0
        } action: { _, moved in
            position = moved
        }
        .accessibilityHidden(true)
    }

    /// Fitted to the width and held to the top: filling the screen put the picture under the headline.
    private func footage(_ index: Int) -> some View {
        let moves = !reduceMotion
        return GeometryReader { proxy in
            Image(Self.pages[index].poster)
                .resizable()
                .aspectRatio(9 / 16, contentMode: .fit)
                .overlay {
                    if moves, let url = Bundle.main.url(forResource: Self.pages[index].clip, withExtension: "mp4") {
                        clip(index, url: url)
                    }
                }
                // The picture trails the finger, which is what gives the swipe depth.
                .offset(x: moves ? (Double(index) - position) * proxy.size.width * 0.14 : 0)
                .scaleEffect(moves ? 1 + 0.28 * min(abs(Double(index) - position), 1) : 1, anchor: .top)
        }
        // Each lies over the one before it and comes in on top, so the screen never dims between two.
        .opacity(min(max(position - Double(index - 1), 0), 1))
        .accessibilityHidden(true)
    }

    private func clip(_ index: Int, url: URL) -> some View {
        ClipReel(
            isPlaying: isPlaying && page == index,
            clip: url,
            replay: visits[index],
            leadOut: Self.dissolve,
            onProgress: { if page == index { progress.clock.report($0, length: $1, at: .now) } },
            onEnd: { show((index + 1) % Self.pages.count, over: Self.dissolve) }
        )
    }

    private func show(_ next: Int, over duration: TimeInterval) {
        withAnimation(.easeInOut(duration: duration)) { position = Double(next) }
        // Unanimated, and unseen: the surface has nothing on it.
        page = next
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
                        .frame(height: 28)
                        .padding(.horizontal, 4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "Video \(index + 1)"))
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
