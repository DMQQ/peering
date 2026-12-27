/// The one owner of whether this Mac is listening for phones: which server is the current one, what the window shows for it, and who is connected. The host sends what happened and carries out the effects that come back, and nothing else changes the state.
public struct HostListening<Reason: Sendable & Equatable>: Sendable, Equatable {
    /// Names one server. Each start takes a new one, which is how something an earlier server reports late is told from the one running now.
    public typealias Generation = UInt64

    public enum State: Sendable, Equatable {
        case idle
        /// A server is being put up, or is up with its listener not ready yet.
        case starting(Generation)
        /// The server is kept, since its listener opens by itself once the network is there, and the reason is shown meanwhile.
        case waiting(Generation, Reason)
        case listening(Generation, port: UInt16)
        /// The teardown is running, to end idle or on the reason a listener died of. Start is not heard here: taking a display down turns the run loop, and a server begun then would be stopped by the teardown still under way.
        case stopping(becauseOf: Reason?)
        /// Nothing is up, and Start works.
        case failed(Reason)
    }

    /// What the window and the menu bar say.
    public enum Shown: Sendable, Equatable {
        case idle
        case starting
        case listening(port: UInt16)
        case failed(Reason)

        public var isListening: Bool {
            if case .listening = self { return true }
            return false
        }
    }

    public enum Input: Sendable, Equatable {
        /// `permitted` is false while a permission the host cannot work without is missing.
        case startAsked(permitted: Bool)
        case stopAsked
        /// The host has carried out ``Effect/stopServer``.
        case tornDown
        /// Nothing could be put up for this generation, so there is nothing to take down either.
        case couldNotPrepare(Reason, of: Generation)
        /// `outlivesItsServer` is the host's word on whether the event still means something once its server is no longer the current one.
        case server(ServerEvent, of: Generation, outlivesItsServer: Bool)
    }

    public enum ServerEvent: Sendable, Equatable {
        case listenerReady(port: UInt16)
        /// The listener is gone for good and nothing can connect.
        case listenerFailed(Reason)
        /// One connection or one feature failed, or the listener is waiting for a network.
        case problem(Reason)
        case clientConnected(String)
        case clientDisconnected(String)
        /// Anything no state is kept for here: the listener's own end, the steps of a pairing.
        case other
    }

    /// In the order the host carries them out.
    public enum Effect: Sendable, Equatable {
        /// Put up a server whose events come back under this generation.
        case startServer(Generation)
        /// The event is heard: what it says about itself (its log line, its client's row, its pairing prompt) is applied.
        case apply
        /// The event is from a server already stopped or replaced and says nothing that outlives it.
        case ignoreLate
        /// Nobody is connected any more; the server stays up.
        case lastClientLeft
        /// Everything on for the phones is undone, before they are forgotten.
        case endSessionEffects
        /// The client list is emptied and each open session closed: a server being stopped may never report them.
        case forgetClients
        /// The server and what was put up with it go, and ``Input/tornDown`` follows.
        case stopServer
    }

    public private(set) var state: State = .idle
    public private(set) var connectedClients: Set<String> = []
    private var lastGeneration: Generation = 0

    public init() {}

    /// The server whose events are heard in full. None while nothing is up or the teardown is running.
    public var currentGeneration: Generation? {
        switch state {
        case .starting(let generation), .waiting(let generation, _), .listening(let generation, _): generation
        case .idle, .stopping, .failed: nil
        }
    }

    /// Whether something asked for under this generation may still be carried out: only while its server is the one running. What a stopped server's session asked for would be turned on with no ending left to undo it.
    public func isCurrent(_ generation: Generation) -> Bool {
        generation == currentGeneration
    }

    public var shown: Shown {
        switch state {
        case .idle, .stopping(.none): .idle
        case .starting: .starting
        case .listening(_, let port): .listening(port: port)
        case .waiting(_, let reason), .failed(let reason), .stopping(.some(let reason)): .failed(reason)
        }
    }

    public mutating func handle(_ input: Input) -> [Effect] {
        switch input {
        case .startAsked(let permitted):
            return start(permitted: permitted)
        case .stopAsked:
            return takeDown(becauseOf: nil)
        case .tornDown:
            guard case .stopping(let reason) = state else { return [] }
            state = reason.map(State.failed) ?? .idle
            return []
        case .couldNotPrepare(let reason, let generation):
            guard case .starting(generation) = state else { return [] }
            state = .failed(reason)
            return []
        case .server(let event, let generation, let outlivesItsServer):
            // A late event that outlives its server is applied for what it says about itself and moves nothing here.
            guard isCurrent(generation) else { return outlivesItsServer ? [.apply] : [.ignoreLate] }
            return heard(event, from: generation)
        }
    }

    private mutating func start(permitted: Bool) -> [Effect] {
        switch state {
        case .idle, .failed: break
        case .starting, .waiting, .listening, .stopping: return []
        }
        guard permitted else {
            state = .idle
            return []
        }
        lastGeneration += 1
        state = .starting(lastGeneration)
        return [.startServer(lastGeneration)]
    }

    /// Whatever the state, a stop asked with nothing up included: every step is safe on what is not there, and it is what takes a failure's text off the window.
    private mutating func takeDown(becauseOf reason: Reason?) -> [Effect] {
        if case .stopping = state { return [] }
        state = .stopping(becauseOf: reason)
        connectedClients = []
        return [.endSessionEffects, .forgetClients, .stopServer]
    }

    private mutating func heard(_ event: ServerEvent, from generation: Generation) -> [Effect] {
        switch event {
        case .listenerReady(let port):
            state = .listening(generation, port: port)
        case .listenerFailed(let reason):
            return [.apply] + takeDown(becauseOf: reason)
        case .problem(let reason):
            // Shown only while the listener is not ready: one bad client must not blank out a healthy listener.
            if case .listening = state { break }
            state = .waiting(generation, reason)
        case .clientConnected(let client):
            connectedClients.insert(client)
        case .clientDisconnected(let client):
            connectedClients.remove(client)
            // Also for a client that was not listed: nobody is connected either way, and the undo is safe to run again.
            if connectedClients.isEmpty { return [.apply, .lastClientLeft] }
        case .other:
            break
        }
        return [.apply]
    }
}
