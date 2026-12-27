import Foundation

extension ClientSession {
    func armHandshakeDeadline(seconds: TimeInterval = ConnectDeadlines.handshake) {
        let deadline = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.handshakeDeadlineReached()
        }
        keep(deadline, as: \.handshakeDeadline)
    }

    private func handshakeDeadlineReached() {
        if lock.withLock({ lifecycle.awaitsTheMac }) { fail(Failure.handshakeTimedOut) }
    }
}
