import PeeringKit
import SwiftUI

extension SessionSurface {
    /// The trackpad covers the screen's own controls, which stay underneath: VoiceOver would otherwise find both docks.
    var isUnderRemoteDock: Bool {
        guard let session = model.activeSession else { return false }
        return session.modeResolved && session.mode == .remote
    }

    @ViewBuilder
    var remoteDock: some View {
        if isUnderRemoteDock {
            RemoteDockView()
                .transition(.opacity)
        }
    }
}
