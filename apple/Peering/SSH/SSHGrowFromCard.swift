import SSHCore
import SwiftUI

/// The tapped server card becomes the connecting screen, as a Mac's card does. The position is taken once, so no later connect reuses it.
struct SSHGrowFromCard: ViewModifier {
    let model: SSHModel
    let host: SSHHost

    @State private var origin: CGRect?
    @State private var isReady = false

    func body(content: Content) -> some View {
        Group {
            if isReady {
                content.modifier(GrowFromCard(origin: origin) {
                    SSHTerminalPicture(lines: model.preview(of: host), isLocked: host.lock.isLocked)
                        .background(ColorPalette.backdrop)
                })
            } else {
                Color.clear
            }
        }
        .onAppear {
            origin = model.cardOrigin
            model.cardOrigin = nil
            isReady = true
        }
    }
}
