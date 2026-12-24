import SwiftUI

/// The ring of a click made away from the picture (trackpad, joystick), drawn round the pointer it landed at.
struct ClickRing: View {
    static let diameter: CGFloat = 40

    /// Each change flashes the ring once.
    let clicks: Int

    var body: some View {
        Circle()
            .fill(.white.opacity(0.3))
            .strokeBorder(.white, lineWidth: 2)
            .shadow(color: .black.opacity(0.45), radius: 1)
            .frame(width: Self.diameter, height: Self.diameter)
            .keyframeAnimator(initialValue: 0.0, trigger: clicks) { ring, opacity in
                ring.opacity(opacity)
            } keyframes: { _ in
                LinearKeyframe(1, duration: 0.04)
                LinearKeyframe(1, duration: 0.3)
                LinearKeyframe(0, duration: 0.25)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
