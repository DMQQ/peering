import Foundation

/// A callback its owner may set after the queue that calls it is already running. What is reported before then is held, up to ``limit``, and handed over on the queue, in order, once a handler is set.
///
/// `@unchecked Sendable`: `lock` guards `handler` and `held`.
final class LateHandler<Handler: Sendable>: @unchecked Sendable {
    typealias Report = @Sendable (Handler) -> Void

    /// More than this before anyone listens and the newest are dropped, as every one was when the handler was a bare property.
    static var limit: Int { 64 }

    private let lock = NSLock()
    private let queue: DispatchQueue
    private var handler: Handler?
    private var held: [Report] = []

    init(queue: DispatchQueue, handler: Handler? = nil) {
        self.queue = queue
        self.handler = handler
    }

    var current: Handler? { lock.withLock { handler } }

    /// From any thread. What was held reaches `new` on the queue.
    func set(_ new: Handler?) {
        lock.withLock { handler = new }
        guard new != nil else { return }
        queue.async { [self] in handOverHeld() }
    }

    /// On the queue. `report` calls the handler with what happened.
    func report(_ report: @escaping Report) {
        if let handler = handlerOrHold(report) { report(handler) }
    }

    private func handOverHeld() {
        let (handler, reports) = takeHeld()
        guard let handler else { return }
        for report in reports { report(handler) }
    }

    // These two lock by hand: Swift 6.3.3 never finishes compiling a `withLock` closure here that returns the generic handler.

    /// The handler to call now, or nil with `report` held for later.
    private func handlerOrHold(_ report: @escaping Report) -> Handler? {
        lock.lock()
        defer { lock.unlock() }
        // Behind anything still held, so a handler set a moment ago hears events in the order they happened.
        if let handler, held.isEmpty { return handler }
        if held.count < Self.limit { held.append(report) }
        return nil
    }

    private func takeHeld() -> (Handler?, [Report]) {
        lock.lock()
        defer { lock.unlock() }
        guard let handler else { return (nil, []) }
        defer { held = [] }
        return (handler, held)
    }
}
