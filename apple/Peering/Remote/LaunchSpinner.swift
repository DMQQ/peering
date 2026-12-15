import SwiftUI

/// Dims an app's icon and turns a spinner over it while the Mac is still opening the app.
struct LaunchSpinner: ViewModifier {
    let isLaunching: Bool
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        content
            .overlay {
                if isLaunching {
                    ZStack {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).fill(.black.opacity(0.5))
                        ProgressView().tint(.white)
                    }
                    .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.15), value: isLaunching)
    }
}
