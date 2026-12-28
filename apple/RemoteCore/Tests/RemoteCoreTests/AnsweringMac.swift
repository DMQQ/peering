import Foundation

@testable import RemoteCore

/// Plays the Mac's half of the ping exchange on a control link and keeps everything else it receives, so a test can let a session run for seconds and then look at what the phone asked for.
final class AnsweringMac: @unchecked Sendable {
    /// Guards `received` and `answering`.
    private let lock = NSLock()
    private var received: [Frame] = []
    private var answering: Bool
    private var reader: Task<Void, Never>?

    init(_ link: MacLink, answersPings: Bool) {
        answering = answersPings
        reader = Task { [weak self] in
            while !Task.isCancelled, let frame = await link.next(within: 30) {
                guard let self else { return }
                let answer = self.lock.withLock { () -> Bool in
                    self.received.append(frame)
                    return self.answering && frame.kind == .ping
                }
                if answer { link.send(Frame(kind: .pong, payload: frame.payload)) }
            }
        }
    }

    deinit { reader?.cancel() }

    func answerPings(_ answers: Bool) {
        lock.withLock { answering = answers }
    }

    func frames(_ kind: MessageKind) -> [Frame] {
        lock.withLock { received.filter { $0.kind == kind } }
    }

    var commands: [RemoteCommand] {
        frames(.command).compactMap { try? MessageCodec.decode(RemoteCommand.self, from: $0.payload) }
    }
}

extension ClientSession {
    /// When the Mac last answered a ping, for a test that then waits for the next answer.
    var lastReplyAt: ContinuousClock.Instant? { lock.withLock { liveness.lastReplyAt } }

    /// Whether a pong has arrived since `earlier`, the stamp read before the test asked; nil when none had come by then.
    func hasBeenAnswered(since earlier: ContinuousClock.Instant?) -> Bool {
        guard let latest = lastReplyAt else { return false }
        return earlier.map { latest > $0 } ?? true
    }
}

func waitUntil(within seconds: TimeInterval, _ condition: () -> Bool) async -> Bool {
    let deadline = Date().addingTimeInterval(seconds)
    while Date() < deadline {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(50))
    }
    return condition()
}
