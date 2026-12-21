import PeeringKit
import RemoteCore

extension SessionModel {
    /// The Mac's settings as it last reported them. `nil` from a Mac that does not report any.
    var macHostSettings: HostSettings? { activeSession?.hostSettings }

    var canChangeMacHost: Bool {
        phase == .ready && activeSession?.wire?.serverHello?.acceptsHostSettings == true
    }

    /// The stream choices are this phone's own and are remembered for every Mac. The rest are the Mac's and go only while connected.
    func changeMacHost(_ patch: HostSettings) {
        PhoneStreamChoices().remember(patch)
        guard canChangeMacHost, let session = activeSession else { return }
        session.hostSettings = session.hostSettings?.applying(patch)
        send(.setHostSettings(patch))
    }
}

extension MacSession {
    /// Every arrival at ready, a reconnect included: the Mac puts its own values back when a phone leaves.
    func sendStreamChoices() {
        guard wire?.serverHello?.acceptsHostSettings == true, let patch = PhoneStreamChoices().patch else { return }
        wire?.send(.setHostSettings(patch))
    }
}
