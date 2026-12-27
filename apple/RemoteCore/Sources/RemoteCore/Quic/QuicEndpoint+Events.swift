import Foundation

extension QuicEndpoint {
    /// What the endpoint tells its owner, each on `queue`. Handed to ``start(_:)`` and set there, on the queue: assigned as properties from the owner's thread, they were written while the queue was already reading them.
    public struct Events: Sendable {
        /// After every batch of packets or a timeout, so the owner can read streams and datagrams and queue replies.
        public var onActivity: (@Sendable (QuicConnection) -> Void)?
        /// After packets have been written.
        public var onFlushed: (@Sendable () -> Void)?
        /// Once, when the connection has closed, by either end or by its idle timeout.
        public var onClosed: (@Sendable (QuicConnection) -> Void)?

        public init(
            onActivity: (@Sendable (QuicConnection) -> Void)? = nil,
            onFlushed: (@Sendable () -> Void)? = nil,
            onClosed: (@Sendable (QuicConnection) -> Void)? = nil
        ) {
            self.onActivity = onActivity
            self.onFlushed = onFlushed
            self.onClosed = onClosed
        }
    }
}
