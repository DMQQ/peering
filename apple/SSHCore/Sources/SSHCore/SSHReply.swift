import Foundation

typealias SSHBrowseReply = SSHReply<SSHBrowseResult>

/// The one way to answer a request made of a session: the caller's continuation is resumed at most once, by whichever of the answer, the deadline and the session's end comes first.
final class SSHReply<Value: Sendable>: @unchecked Sendable {
    private let continuation: CheckedContinuation<Value, any Error>
    // `isResolved` is guarded by `lock`.
    private let lock = NSLock()
    private var isResolved = false

    init(_ continuation: CheckedContinuation<Value, any Error>) {
        self.continuation = continuation
    }

    var isAnswered: Bool { lock.withLock { isResolved } }

    /// - Returns: whether the caller got `result`. One that came too late is still the sender's to clean up.
    @discardableResult
    func resume(returning result: Value) -> Bool {
        guard claim() else { return false }
        continuation.resume(returning: result)
        return true
    }

    func resume(throwing error: any Error) {
        if claim() { continuation.resume(throwing: error) }
    }

    private func claim() -> Bool {
        lock.withLock {
            defer { isResolved = true }
            return !isResolved
        }
    }
}

extension SSHReply where Value == SSHBrowseResult {
    /// Answers with a failure once `delay` passes, unless the real answer got there first.
    func expire(after delay: Duration) {
        Task {
            try? await Task.sleep(for: delay)
            resume(throwing: SSHSessionError.browse("The server did not answer in time."))
        }
    }
}
