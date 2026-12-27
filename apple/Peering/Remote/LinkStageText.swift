import SwiftUI

/// The words and controls of the connecting and reconnecting screens: name at the top, the steps and buttons in a block at the bottom, both beside the Mac on a sideways phone.
struct LinkStageText<Steps: View, Buttons: View>: View {
    let title: String
    let detail: String
    let isBesideStage: Bool
    /// What the words measure, for the Mac drawn between them.
    @Binding var room: StageRoom
    @ViewBuilder var steps: () -> Steps
    @ViewBuilder var buttons: () -> Buttons

    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        VStack(spacing: 0) {
            heading
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { room.top = $0 }
            Spacer(minLength: 12)
            // Offered the room before the gap above it: at a large text size the block grows up into that gap and the Mac gives way, never the steps or the buttons.
            LinkStageBlock(minHeight: ConnectingStage<EmptyView>.textBottom - ConnectingStage<EmptyView>.bottomInset) {
                ViewThatFits(in: .vertical) {
                    steps()
                    ScrollView { steps() }.scrollIndicators(.hidden)
                }
                .frame(maxWidth: 340)
                VStack(spacing: 0) { buttons() }.frame(maxWidth: 420)
            }
            .padding(.bottom, ConnectingStage<EmptyView>.bottomInset)
            .layoutPriority(1)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { room.bottom = $0 }
        }
        // The same gap as under the buttons, so they sit evenly in the corner of the screen.
        .padding(.horizontal, ConnectingStage<EmptyView>.bottomInset)
        .shadow(color: .black.opacity(0.45), radius: 10, y: 2)
        .besideStage(verticalSizeClass == .compact && isBesideStage)
    }

    private var heading: some View {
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
            // Under the name, where it is read first; a two-line slot so nothing below it moves when the wording changes. It grows only for a sentence that a large text size would otherwise cut short.
            Text(detail)
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.75))
                .multilineTextAlignment(.center)
                .lineLimit(2...4)
                .contentTransition(.opacity)
                .padding(.top, 8)
        }
    }
}
