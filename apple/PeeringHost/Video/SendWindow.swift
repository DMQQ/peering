import Foundation
import RemoteCore

/// What the send path did over the last few seconds, so a stutter can be told apart: a slow send shows as long sends and drops, a slow capture or encoder as few frames arriving at all.
struct SendWindow {
    private static let length: TimeInterval = 5
    private static let slowSend: TimeInterval = 0.1

    private var startedAt: TimeInterval?
    private var arrived = 0
    private var sent = 0
    private var dropped = 0
    private var sendSeconds: TimeInterval = 0
    private var slowestSend: TimeInterval = 0
    /// Carried from one window to the next. Asked whether the window was troubled, so it passes the first calm window after trouble and then one calm window a minute.
    private var calmSummary = LogChangeGate<Bool>(repeatingAfter: .seconds(60))

    mutating func noteArrival() { arrived += 1 }
    mutating func noteDrop() { dropped += 1 }

    /// A send finished. Once the window is full it starts the next and returns the summary: always for a window that dropped a frame or had a slow send, once a minute for a calm one.
    mutating func noteSent(tookSeconds: TimeInterval, at now: TimeInterval) -> String? {
        let start = startedAt ?? now
        startedAt = start
        sent += 1
        sendSeconds += tookSeconds
        slowestSend = max(slowestSend, tookSeconds)
        let elapsed = now - start
        guard elapsed >= Self.length else { return nil }
        let troubled = dropped > 0 || slowestSend >= Self.slowSend
        let worthALine = calmSummary.passes(troubled) || troubled
        let summary = worthALine ? String(
            format: "send path · %.0f frames/s in, %.0f/s out, %d dropped · send avg %.1f ms, slowest %.0f ms",
            Double(arrived) / elapsed, Double(sent) / elapsed, dropped,
            sendSeconds / Double(sent) * 1000, slowestSend * 1000
        ) : nil
        var next = SendWindow()
        next.startedAt = now
        next.calmSummary = calmSummary
        self = next
        return summary
    }
}
