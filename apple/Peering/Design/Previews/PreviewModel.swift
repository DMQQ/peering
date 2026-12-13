#if DEBUG
import PeeringKit
import RemoteCore
import SwiftUI

/// A state of the app a preview can ask for by name. Every preview takes its model from here, so a canvas shows the
/// same Macs and the same wording as every other canvas.
enum PreviewState {
    /// A first launch: nothing paired, nothing on the network.
    case noMacs
    /// Two Macs paired, neither on this network.
    case pairedMacsAway
    /// Two Macs paired, one of them listed nearby, plus an unpaired Mac nearby.
    case macsNearby
    /// A Mac being dialled over `path`.
    case connecting(ConnectionPath)
    /// A Mac open and showing its screen over `path`.
    case connected(ConnectionPath)
    /// A dial that ended with `message`.
    case failed(String)
}

extension SessionModel {
    /// A model in `state`, with nothing dialled and nothing sent.
    static func preview(_ state: PreviewState = .macsNearby) -> SessionModel {
        let model = SessionModel()
        switch state {
        case .noMacs:
            break
        case .pairedMacsAway:
            model.pairPreviewMacs()
        case .macsNearby:
            model.pairPreviewMacs()
            model.hosts = [PreviewMacs.nearby(PreviewMacs.studio), PreviewMacs.nearby(PreviewMacs.office)]
        case .connecting(let path):
            model.pairPreviewMacs()
            model.openPreviewSession(phase: .connecting, path: path)
        case .connected(let path):
            model.pairPreviewMacs()
            model.openPreviewSession(phase: .ready, path: path)
        case .failed(let message):
            model.pairPreviewMacs()
            model.openPreviewSession(phase: .failed(message), path: .relay)
        }
        return model
    }

    private func pairPreviewMacs() {
        for mac in [PreviewMacs.studio, PreviewMacs.laptop] {
            hostNames[mac.id] = mac.name
        }
        pairedHostIDs = [PreviewMacs.studio.id, PreviewMacs.laptop.id]
    }

    private func openPreviewSession(phase: ClientSession.Phase, path: ConnectionPath) {
        let session = MacSession(model: self, renderer: renderer)
        session.hostID = PreviewMacs.studio.id
        session.hostName = PreviewMacs.studio.name
        session.connectionPath = path
        session.phase = phase
        session.hasBeenReady = phase == .ready
        place(session, replacing: nil)
        activeSessionID = session.id
    }
}

extension View {
    /// The environment every app view expects, around a model in `state`.
    func previewEnvironment(_ state: PreviewState = .macsNearby) -> some View {
        let model = SessionModel.preview(state)
        return environment(model)
            .environment(model.storeManager)
            .preferredColorScheme(.dark)
    }
}
#endif
