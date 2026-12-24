import SSHCore
import SwiftUI

/// The Mac's connecting screen for a server: name, a terminal that narrates the dial, one way out.
struct SSHConnectingStage: View {
    let host: SSHHost
    let stage: SSHConnectStage
    let cancel: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Text(host.displayName)
                .font(DisplayFont.display(.largeTitle))
                .foregroundStyle(ColorPalette.ink)
                .multilineTextAlignment(.center)
            Text(host.detail)
                .font(.footnote.monospaced())
                .foregroundStyle(.secondary)
                .padding(.top, 4)

            SSHLiveTerminal(command: "ssh \(host.detail)", stage: stage)
                .padding(.vertical, 24)

            Button(action: cancel) {
                DisconnectLabel(title: String(localized: "Cancel"))
            }
            .buttonStyle(RailButtonStyle(scale: 0.98))
        }
        .frame(maxWidth: 420)
        .padding(.horizontal, ConnectingStage<EmptyView>.bottomInset)
        // The card transition draws under the safe areas, so the name clears the status bar by hand.
        .padding(.top, DeviceScene.topInset + 24)
        .padding(.bottom, ConnectingStage<EmptyView>.bottomInset)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
