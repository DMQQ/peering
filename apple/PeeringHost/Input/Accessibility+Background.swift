import ApplicationServices
import Foundation

extension Accessibility {
    /// One piece of work at a time, in the order asked, so a raise asked for second lands second.
    private static let calls = DispatchQueue(label: "pl.dmq.peering.host.accessibility-calls", qos: .userInitiated)

    /// Runs what the main actor wants of the app `pid` off the main thread, which each unanswered call would hold for the whole limit.
    /// Except for our own app: its windows answer on the thread that asks, and off the main one that deadlocks SwiftUI. See ``OwnWindows``.
    static func ask<Answer: Sendable>(_ pid: pid_t, _ work: @escaping @Sendable () -> Answer) async -> Answer {
        let queue = pid == getpid() ? DispatchQueue.main : calls
        return await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: work()) }
        }
    }
}
