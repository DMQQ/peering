import SwiftUI

/// The words and controls of the connecting and reconnecting screens: name at the top, the steps and buttons in a fixed block at the bottom, both beside the Mac on a sideways phone.
struct LinkStageText<Steps: View, Buttons: View>: View {
    let title: String
    let detail: String
    let isBesideStage: Bool
    @ViewBuilder var steps: () -> Steps
    @ViewBuilder var buttons: () -> Buttons

    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        VStack(spacing: 0) {
            Text(title)
                .font(DisplayFont.display(28))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                // From the real inset: this screen ignores the safe areas, so a fixed number sat the name under the status bar.
                .padding(.top, verticalSizeClass == .compact ? 24 : DeviceScene.topInset + 56)
                .contentTransition(.opacity)
                .animation(.easeInOut(duration: 0.3), value: title)
            // Under the name, where it is read first; a fixed two-line slot so nothing below it moves when the wording changes.
            Text(detail)
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.75))
                .multilineTextAlignment(.center)
                .lineLimit(2, reservesSpace: true)
                .contentTransition(.opacity)
                .padding(.top, 8)
            Spacer(minLength: 0)
            // A fixed block: the steps start at the same place however many there are, and the buttons rest on the bottom edge.
            VStack(spacing: 10) {
                steps().frame(maxWidth: 340)
                Spacer(minLength: 0)
                buttons().frame(maxWidth: 420)
            }
            .frame(height: ConnectingStage<EmptyView>.textBottom - ConnectingStage<EmptyView>.bottomInset)
            .padding(.bottom, ConnectingStage<EmptyView>.bottomInset)
        }
        // The same gap as under the buttons, so they sit evenly in the corner of the screen.
        .padding(.horizontal, ConnectingStage<EmptyView>.bottomInset)
        .shadow(color: .black.opacity(0.45), radius: 10, y: 2)
        .besideStage(verticalSizeClass == .compact && isBesideStage)
    }
}
