import PeeringKit
import SwiftUI

/// Where the fingers are on the pad, and whether this pad has moved the pointer. A class of its own so the dock's body does not read it: a view that did was rebuilt on every sample of a 120 Hz drag, and the pointer stuttered behind it.
@Observable
final class RemoteDockTouch {
    var points: [CGPoint] = []
    @ObservationIgnored var hasPlacedPointer = false
}

/// The only reader of the finger's position, so a move redraws the dots and nothing else.
struct RemoteDockTouchField: View {
    let touch: RemoteDockTouch
    let ripple: RemoteDockRipple?

    var body: some View {
        // As large as the pad gets, and cut to what it is: sized with it, every frame of the pad growing drew the whole field again.
        Color.clear.overlay(alignment: .topLeading) {
            RemoteDockDotField(touches: touch.points, ripple: ripple)
                .containerRelativeFrame([.horizontal, .vertical]) { length, axis in
                    axis == .horizontal ? length - ChromeMetrics.edgeInset * 2 : length
                }
        }
    }
}

final class RemoteDockEngineBox {
    var engine = TrackpadEngine()
    /// Here and not in the dock's state, which rebuilt the dock on every frame of the pad growing.
    var padSize = CGSize.zero
}

#if DEBUG
#Preview("Two fingers on the pad") {
    let touch: RemoteDockTouch = {
        let touch = RemoteDockTouch()
        touch.points = [CGPoint(x: 90, y: 80), CGPoint(x: 210, y: 140)]
        return touch
    }()
    RemoteDockTouchField(touch: touch, ripple: nil)
        .frame(height: 220)
        .background(ColorPalette.backdrop)
        .preferredColorScheme(.dark)
}
#endif
