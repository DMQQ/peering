import SwiftUI

/// Over a picture that was arriving and stopped: the last frame is dimmed so it cannot be taken for a live one, and the layer takes every touch so nothing lands on a Mac the user is not seeing.
struct StreamPausedNotice: View {
    let retry: () -> Void
    let disconnect: () -> Void
    /// The foot of the screen under an open sheet, which the buttons stay clear of.
    var coveredHeight: CGFloat = 0

    var body: some View {
        ZStack {
            Color.black.opacity(0.62).ignoresSafeArea()
            VStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 26, weight: .semibold))
                    .padding(.bottom, 4)
                    .accessibilityHidden(true)
                Text("Stream frozen")
                    .font(.title3.weight(.bold))
                Text("This is the last one your Mac sent")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.75))
                Button(action: retry) {
                    Label("Retry", systemImage: "arrow.clockwise")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(width: 190, height: 44)
                        .background(ColorPalette.accent, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(RailButtonStyle(scale: 0.96, haptic: true))
                .padding(.top, 14)
                Button(action: disconnect) {
                    Text("Disconnect")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white.opacity(0.75))
                        .frame(width: 190, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(RailButtonStyle(scale: 0.96, haptic: true))
            }
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 32)
            .padding(.bottom, coveredHeight)
            .animation(Motion.settle, value: coveredHeight)
        }
        .contentShape(Rectangle())
    }
}
