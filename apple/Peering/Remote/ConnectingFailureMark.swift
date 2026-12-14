import SwiftUI
import UIKit

/// An exclamation inside a ring that pops in, shakes once and sends out a single pulse, so a failed connection is
/// noticed on the wallpaper stage rather than read a moment later.
struct ConnectingFailureMark: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var popped = false
    @State private var shake: CGFloat = 0
    @State private var pulse = false

    var body: some View {
        ZStack {
            Circle()
                .stroke(.white, lineWidth: 2)
                .scaleEffect(pulse ? 1.9 : 1)
                .opacity(pulse ? 0 : 0.7)
            Circle()
                .stroke(.white, lineWidth: 3)
            VStack(spacing: 5) {
                Capsule().fill(.white).frame(width: 4, height: 17)
                Circle().fill(.white).frame(width: 5, height: 5)
            }
        }
        .frame(width: 52, height: 52)
        .scaleEffect(popped ? 1 : 0.4)
        .opacity(popped ? 1 : 0)
        .offset(x: shake)
        .onAppear {
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            if reduceMotion { popped = true; return }
            withAnimation(.spring(response: 0.3, dampingFraction: 0.55)) { popped = true }
            withAnimation(.linear(duration: 0.06).delay(0.2).repeatCount(5, autoreverses: true)) { shake = 5 }
            withAnimation(.easeOut(duration: 0.9).delay(0.2)) { pulse = true }
        }
    }
}
