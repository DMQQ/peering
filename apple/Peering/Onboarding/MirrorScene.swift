import SwiftUI

/// A drawn Mac and the iPhone steering it: the pointer on the Mac follows the finger on the phone's trackpad. Says what the app does without a word, and needs no photograph.
struct MirrorScene: View {
    /// Where the pointer goes, as fractions of the desktop, round and round.
    private static let stops: [CGPoint] = [
        CGPoint(x: 0.30, y: 0.34), CGPoint(x: 0.68, y: 0.52), CGPoint(x: 0.50, y: 0.86), CGPoint(x: 0.22, y: 0.62),
    ]

    @State private var appeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { box in
            let macHeight = min(box.size.width * 0.78 / MacStageMetrics.aspect, box.size.height * 0.72)
            let phoneWidth = macHeight * 0.42
            ZStack {
                PhaseAnimator(Array(Self.stops.indices)) { index in
                    pair(pointer: Self.stops[reduceMotion ? 0 : index], macHeight: macHeight, phoneWidth: phoneWidth)
                } animation: { _ in
                    .timingCurve(0.45, 0, 0.2, 1, duration: 1.1).delay(0.35)
                }
            }
            .frame(width: box.size.width, height: box.size.height)
        }
        .onAppear { appeared = true }
        .accessibilityHidden(true)
    }

    private func pair(pointer: CGPoint, macHeight: CGFloat, phoneWidth: CGFloat) -> some View {
        let macWidth = macHeight * MacStageMetrics.aspect
        let shown = appeared || reduceMotion
        return ZStack {
            MacDrawing(displayHeight: macHeight) { DrawnDesktop(pointer: pointer) }
                .offset(x: -phoneWidth * 0.28, y: -macHeight * 0.12 + (shown ? 0 : 40))
                .opacity(shown ? 1 : 0)
                .animation(.spring(response: 0.8, dampingFraction: 0.82), value: appeared)

            PhoneDrawing(screenWidth: phoneWidth) { phoneScreen(pointer: pointer, width: phoneWidth) }
                .rotationEffect(.degrees(shown ? 5 : 18))
                .offset(x: macWidth * 0.5 - phoneWidth * 0.3 + (shown ? 0 : 90), y: macHeight * 0.2)
                .opacity(shown ? 1 : 0)
                .animation(.spring(response: 0.85, dampingFraction: 0.78).delay(0.18), value: appeared)
        }
    }

    /// The app as it is held upright: the Mac's picture above, the trackpad under it.
    private func phoneScreen(pointer: CGPoint, width: CGFloat) -> some View {
        ZStack {
            Color.black
            VStack(spacing: width * 0.08) {
                DrawnDesktop(pointer: pointer)
                    .frame(width: width, height: width / MacStageMetrics.aspect)
                    .padding(.top, width * 0.36)
                RoundedRectangle(cornerRadius: width * 0.1, style: .continuous)
                    .fill(.white.opacity(0.1))
                    .overlay {
                        GeometryReader { pad in
                            Circle()
                                .fill(.white.opacity(0.75))
                                .frame(width: width * 0.16, height: width * 0.16)
                                .position(x: pad.size.width * pointer.x, y: pad.size.height * pointer.y)
                        }
                    }
                    .padding([.horizontal, .bottom], width * 0.08)
            }
        }
    }
}

#if DEBUG
#Preview {
    MirrorScene()
        .frame(height: 360)
        .background(ColorPalette.backdrop)
}
#endif
