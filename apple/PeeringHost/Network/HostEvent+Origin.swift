extension HostEvent {
    /// Whether the event still means something once the server that sent it has been stopped or replaced.
    /// The listener's own end and a pairing's outcome are about things that outlive it. A client's arrival or departure, a pairing code and a failure are about its listener, and applied late they would land on the next server's state.
    var outlivesItsServer: Bool {
        switch self {
        case .stopped, .listenerFailed, .pairingAbandoned, .pairingCompleted:
            true
        case .listening, .clientConnected, .clientDisconnected, .pairingCode, .pairingNeedsApproval, .failed:
            false
        }
    }
}
