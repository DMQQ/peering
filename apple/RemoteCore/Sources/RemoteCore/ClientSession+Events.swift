import Foundation

extension ClientSession {
    /// Reports `event`: to ``onEvent`` at once, and onto ``events`` behind everything reported before it. Never with `lock` held.
    /// What the Mac sends is read by one queue, the connection's, so the order of these calls is the order it arrived in.
    func emit(_ event: Event) {
        onEvent(event)
        enqueue(event)
    }

    /// Puts `event` in line for ``events``. Allowed with `lock` held, which is how a phase keeps its place among the steps: it only queues, and nothing of the reader's runs here.
    func enqueue(_ event: Event) {
        guard !event.isMediaFrame else { return }
        eventQueue.yield(event)
    }
}

extension ClientSession.Event {
    /// A frame of the picture or the sound. Taken where it arrives and never queued: at sixty a second, behind a reader that is laying out a screen, the queue would be the latency.
    var isMediaFrame: Bool {
        switch self {
        case .video(.frame), .audio(.frame): true
        default: false
        }
    }
}
