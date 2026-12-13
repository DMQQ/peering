#if DEBUG
import PeeringKit
import RemoteCore
import SwiftUI

/// A state of the app a preview or a UI test can ask for by name. Every preview takes its model from here, and a UI
/// test launches into the same states with `-Peering.seedConnectState <name>`, so both show the same Macs.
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

extension PreviewState {
    /// The states a UI test can launch into: the ones with no session, which need no pretend Mac on a wire.
    init?(launchName: String) {
        switch launchName {
        case "noMacs": self = .noMacs
        case "pairedMacsAway": self = .pairedMacsAway
        case "macsNearby": self = .macsNearby
        default: return nil
        }
    }

    /// The Macs this state has paired, in the order the trusted list shows them.
    var pairedMacIDs: [String] {
        switch self {
        case .noMacs: []
        case .pairedMacsAway, .macsNearby, .connecting, .connected, .failed: [PreviewMacs.studio.id, PreviewMacs.laptop.id]
        }
    }

    /// Set by a UI test. While set, Bonjour is not browsed, so a real Mac on the network cannot change what the test sees.
    static var requestedAtLaunch: PreviewState? {
        UserDefaults.standard.string(forKey: "Peering.seedConnectState").flatMap(Self.init(launchName:))
    }
}

extension SessionModel {
    /// A model in `state`, with nothing dialled and nothing sent.
    static func preview(_ state: PreviewState = .macsNearby) -> SessionModel {
        let model = SessionModel()
        model.apply(state)
        return model
    }

    /// The UI tests' launch arguments: a pretend connected Mac for the agent tests, a named state for the Connect tab.
    func installLaunchSeeds() {
        installSeededMac()
        if let state = PreviewState.requestedAtLaunch { apply(state) }
    }

    private func apply(_ state: PreviewState) {
        switch state {
        case .noMacs:
            break
        case .pairedMacsAway:
            pairPreviewMacs()
        case .macsNearby:
            pairPreviewMacs()
            hosts = [PreviewMacs.nearby(PreviewMacs.studio), PreviewMacs.nearby(PreviewMacs.office)]
        case .connecting(let path):
            pairPreviewMacs()
            openPreviewSession(phase: .connecting, path: path)
        case .connected(let path):
            pairPreviewMacs()
            openPreviewSession(phase: .ready, path: path)
        case .failed(let message):
            pairPreviewMacs()
            openPreviewSession(phase: .failed(message), path: .relay)
        }
    }

    private func pairPreviewMacs() {
        for mac in [PreviewMacs.studio, PreviewMacs.laptop] {
            hostNames[mac.id] = mac.name
        }
        pairedHostIDs = PreviewState.pairedMacsAway.pairedMacIDs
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
