import Foundation
import RemoteCore

/// Plays the Mac's half of the ping exchange on a control link and keeps everything else it receives, so a test can let a session run for seconds and then look at what the phone asked for.
public final class AnsweringMac: @unchecked Sendable {
    /// Guards `received` and `answering`.
    private let lock = NSLock()
    private var received: [Frame] = []
    private var answering: Bool
    private var reader: Task<Void, Never>?

    public init(_ link: MacLink, answersPings: Bool) {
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

    public func answerPings(_ answers: Bool) {
        lock.withLock { answering = answers }
    }

    public func frames(_ kind: MessageKind) -> [Frame] {
        lock.withLock { received.filter { $0.kind == kind } }
    }

    public var commands: [RemoteCommand] {
        frames(.command).compactMap { try? MessageCodec.decode(RemoteCommand.self, from: $0.payload) }
    }
}

public func waitUntil(within seconds: TimeInterval, _ condition: () -> Bool) async -> Bool {
    let deadline = Date().addingTimeInterval(seconds)
    while Date() < deadline {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(50))
    }
    return condition()
}
