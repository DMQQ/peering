@testable import RemoteCore

/// **Both surfaces, not just the event.** A failure during connect reaches the session twice: once
/// from the catch around the connect call, and once from the connection's own close. The first of
/// those to arrive is emitted as an event and the second overwrites `phase` in silence, so which
/// one a reader sees depends on which arrived first. A test that read only the events would be
func failurePhase(_ session: ClientSession) -> String? {
    if case .failed(let message) = session.phase { return message }
    return nil
}
