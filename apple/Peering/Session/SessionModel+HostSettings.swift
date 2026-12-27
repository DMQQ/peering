import PeeringKit
import RemoteCore

extension SessionModel {
    /// The Mac's settings as it last reported them. `nil` from a Mac that does not report any.
    var macHostSettings: HostSettings? { activeSession?.hostSettings }

    var canChangeMacHost: Bool {
        phase == .ready && activeSession?.wire?.serverHello?.acceptsHostSettings == true
    }

    /// The Mac only reports its settings in answer to a message, and the screen-size step count depends on what is streamed, so asking again with nothing to change brings the figures up to date.
    func refreshMacHostSettings() {
        guard canChangeMacHost else { return }
        send(.setHostSettings(HostSettings()))
    }

    /// The stream choices are this phone's own and are remembered for every Mac. The rest are the Mac's: sent now, or kept for the next one connected.
    func changeMacHost(_ patch: HostSettings) {
        PhoneStreamChoices().remember(patch)
        guard canChangeMacHost, let session = activeSession else { return QueuedMacSettings().add(patch) }
        session.hostSettings = session.hostSettings?.applying(patch)
        send(.setHostSettings(patch))
    }
}

extension MacSession {
    /// Every arrival at ready, a reconnect included: the Mac puts its own values back when a phone leaves.
    func sendStreamChoices() {
        guard wire?.serverHello?.acceptsHostSettings == true else { return }
        wire?.send(.setHostSettings(QueuedMacSettings().take(with: PhoneStreamChoices().patch)))
    }
}
