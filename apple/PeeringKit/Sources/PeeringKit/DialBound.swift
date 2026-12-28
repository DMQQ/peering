import Foundation

/// What one dial's wire is feeding, kept where a queue other than the main actor can ask for it. The main actor says what is held and for which dial; the network queue asks with the dial its wire belongs to.
/// A wire that has been replaced still speaks for a moment, and what it says must not reach what the next dial built.
public final class DialBound<Value: Sendable>: @unchecked Sendable {
    /// Guards `held`.
    private let lock = NSLock()
    private var held: (value: Value, dial: Int)?

    public init() {}

    /// Whatever dial it is for: for the side that put it there.
    public var value: Value? { lock.withLock { held?.value } }

    /// Nil for any dial but the one the value was held for.
    public func value(forDial dial: Int) -> Value? {
        lock.withLock { held?.dial == dial ? held?.value : nil }
    }

    /// A nil `value` holds nothing, so what was built for an earlier description of the stream does not outlive it.
    public func hold(_ value: Value?, ofDial dial: Int) {
        replace(with: value.map { ($0, dial) })
    }

    public func release() {
        replace(with: nil)
    }

    private func replace(with next: (value: Value, dial: Int)?) {
        // Taken out under the lock and let go after it: releasing the last reference runs the value's `deinit`, which is a call out.
        let previous = lock.withLock { () -> (value: Value, dial: Int)? in
            defer { held = next }
            return held
        }
        _ = previous
    }
}
