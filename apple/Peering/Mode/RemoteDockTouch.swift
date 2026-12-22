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
        RemoteDockDotField(touches: touch.points, ripple: ripple)
    }
}

final class RemoteDockEngineBox {
    var engine = TrackpadEngine()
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
