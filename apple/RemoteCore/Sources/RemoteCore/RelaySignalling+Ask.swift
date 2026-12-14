import Foundation

extension RelaySignallingConnection {
    /// The one way to ask the relay a question: a fresh socket, a time limit, and the socket closed on every way out.
    /// `receive()` ignores cancellation, so closing the socket from the cancellation handler is what lets the deadline's task group finish.
    static func ask<T: Sendable>(
        at url: URL,
        deadline: TimeInterval,
        exchange: @escaping @Sendable (RelaySignallingConnection) async throws -> T
    ) async throws -> T {
        let connection = RelaySignallingConnection(url: url)
        defer { connection.cancel() }
        do {
            return try await Deadline.run(seconds: deadline) {
                try await withTaskCancellationHandler {
                    try await exchange(connection)
                } onCancel: {
                    connection.cancel()
                }
            }
        } catch is Deadline.Exceeded {
            throw RelaySignallingError.timedOut
        }
    }
}

/// What `hostPresence` has heard so far, kept outside the exchange so a deadline still returns it.
final class PresenceTally: @unchecked Sendable {
    private let lock = NSLock()  // guards both properties
    private var presence: [String: Bool] = [:]
    private var reachable = false

    func heardAnything() { lock.withLock { reachable = true } }
    func record(_ id: String, online: Bool) { lock.withLock { presence[id] = online } }
    var snapshot: (presence: [String: Bool], reachable: Bool) { lock.withLock { (presence, reachable) } }
}
