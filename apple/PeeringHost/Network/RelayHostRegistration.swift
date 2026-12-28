import Foundation
import PeeringKit
import os
import RemoteCore

private let relayLog = Logger(subsystem: "pl.dmq.peering.host", category: "relay")

final class RelayHostRegistration: @unchecked Sendable {
    private let device: DeviceIdentity
    private let identity: SelfSignedIdentity
    private let onSession: @Sendable (RelaySession) -> Void
    private let onStatus: @Sendable (LocalizedStringResource) -> Void
    var onActivityRefused: (@Sendable (RelayActivityRefusal, String?) -> Void)?
    /// The relay cut a session for a spent allowance. It names no session, so the receiver decides which ones the cut can have been.
    var onSessionEnded: (@Sendable (String) -> Void)?
    private let lock = NSLock()
    private var task: Task<Void, Never>?
    private var connection: RelaySignallingConnection?
    private var networkObserver: NetworkChangeObserver?
    private var reconnectRequested = false

    private struct PendingNotification: Sendable {
        let token: String
        let title: String
        let body: String
        let source: String?
        let action: RelayPushAction?
    }

    private var pending = NotificationHoldQueue<PendingNotification>()

    private struct ActivitySend: Sendable {
        let connection: RelaySignallingConnection
        let push: RelayActivityPush
        let completion: (@Sendable () -> Void)?
    }

    /// One queue, so two updates for the same card reach the relay in the order they were raised.
    private let activitySends = SerialAsyncQueue<ActivitySend> { send in
        defer { send.completion?() }
        do {
            try await send.connection.send(.notifyActivity(send.push))
        } catch {
            Analytics.failed(error, in: .relay)
            relayLog.error("the relay did not take a Live Activity update: \(error.localizedDescription, privacy: .public)")
        }
    }

    init(
        device: DeviceIdentity,
        identity: SelfSignedIdentity,
        onSession: @escaping @Sendable (RelaySession) -> Void,
        onStatus: @escaping @Sendable (LocalizedStringResource) -> Void
    ) {
        self.device = device
        self.identity = identity
        self.onSession = onSession
        self.onStatus = onStatus
    }

    func start() {
        lock.lock()
        guard task == nil else { lock.unlock(); return }
        // Detached so the permanent receive loop does not inherit the main actor from `start()`.
        let task = Task.detached { [weak self] in
            guard let self else { return }
            await self.run()
        }
        self.task = task
        networkObserver = NetworkChangeObserver { [weak self] in self?.registerAgain() }
        lock.unlock()
    }

    func notifyDevice(token: String, title: String, body: String, source: String? = nil, action: RelayPushAction? = nil) {
        let fitted = RelayPushLimits.fit(title: title, body: body, source: source, action: action)
        let item = PendingNotification(token: token, title: fitted.title, body: fitted.body, source: fitted.source, action: fitted.action)
        let outcome = lock.withLock { () -> (dropped: Int?, batch: (RelaySignallingConnection, [NotificationHoldQueue<PendingNotification>.Entry])?) in
            let now = ContinuousClock.now
            let dropped = pending.add(item, token: token, source: source, answerable: action != nil, now: now)
            guard dropped != nil, let connection else { return (dropped, nil) }
            return (dropped, (connection, pending.drain(now: now)))
        }

        if let dropped = outcome.dropped, dropped > 0 {
            relayLog.notice("\(dropped, privacy: .public) notification(s) dropped: expired, or more were waiting than the queue covers")
        }
        guard let batch = outcome.batch else {
            if outcome.dropped != nil { relayLog.notice("holding a notification until this Mac is registered with the relay") }
            return
        }
        send(batch.1, over: batch.0)
    }

    /// A Live Activity update is perishable, so unlike a notification it is not held for a relay that is away: the planner sends the latest state again at the next change.
    func notifyActivity(_ push: RelayActivityPush, completion: (@Sendable () -> Void)? = nil) {
        guard let connection = lock.withLock({ self.connection }) else {
            relayLog.notice("a Live Activity update was not sent: this Mac is not registered with the relay")
            completion?()
            return
        }
        activitySends.enqueue(ActivitySend(connection: connection, push: push, completion: completion))
    }

    /// For a device that was unpaired: nothing held for it should reach it later.
    func dropPending(token: String) {
        lock.withLock { pending.forget(token: token) }
    }

    func dropAllPending() {
        lock.withLock { pending.forgetAll() }
    }

    /// Sends a batch in order, and puts back whatever the relay did not take.
    private func send(_ items: [NotificationHoldQueue<PendingNotification>.Entry], over connection: RelaySignallingConnection) {
        guard !items.isEmpty else { return }
        Task.detached { [weak self] in
            for (index, entry) in items.enumerated() {
                let item = entry.item
                do {
                    try await connection.send(.notifyDevice(
                        token: item.token,
                        title: item.title,
                        body: item.body,
                        source: item.source,
                        action: item.action
                    ))
                } catch {
                    Analytics.failed(error, in: .relay)
                    relayLog.error("the relay did not take a notification for \(item.token, privacy: .private): \(error.localizedDescription, privacy: .public)")
                    // Back to the front, in order.
                    self?.requeue(Array(items[index...]))
                    return
                }
            }
        }
    }

    private func flush(over connection: RelaySignallingConnection) {
        let items = lock.withLock { pending.drain(now: .now) }
        send(items, over: connection)
    }

    private func requeue(_ items: [NotificationHoldQueue<PendingNotification>.Entry]) {
        guard !items.isEmpty else { return }
        lock.withLock { pending.requeue(items) }
    }

    func stop() {
        let values = lock.withLock { () -> (Task<Void, Never>?, RelaySignallingConnection?, NetworkChangeObserver?) in
            let values = (task, connection, networkObserver)
            task = nil
            connection = nil
            networkObserver = nil
            return values
        }
        values.0?.cancel()
        values.1?.cancel()
        values.2?.cancel()
    }

    /// After a wake or a network change the old socket may look open and carry nothing, so it is dropped and registered anew without waiting out a back-off.
    private func registerAgain() {
        let current = lock.withLock { () -> RelaySignallingConnection? in
            reconnectRequested = true
            return connection
        }
        relayLog.notice("the network changed or the Mac woke; registering with the relay again")
        current?.cancel()
    }

    private func takeReconnectRequest() -> Bool {
        lock.withLock {
            defer { reconnectRequested = false }
            return reconnectRequested
        }
    }

    private func run() async {
        var policy = ReconnectPolicy()

        while !Task.isCancelled {
            _ = takeReconnectRequest()
            onStatus("Connecting to getpeering.app…")
            let connection = RelaySignallingConnection(url: ProtocolInfo.relaySignallingURL)
            lock.withLock { self.connection = connection }
            do {
                try await register(over: connection, policy: &policy)
            } catch {
                Analytics.failed(error, in: .relay, context: Self.refusalContext(error, stage: "registration"))
                HostTelemetry.relay(error)
                connection.cancel()
                guard !Task.isCancelled else { break }
                onStatus(Self.statusSentence(for: error))
            }

            if takeReconnectRequest() {
                _ = policy.delayAfterEnd(at: .now, jitter: 0)
                continue
            }
            let delay = policy.delayAfterEnd(at: .now, jitter: Double.random(in: 0...1))
            try? await Task.sleep(for: .seconds(delay))
        }
    }

    /// A fixed sentence per kind of failure: a system error's own text can carry the relay's URL into the feed.
    private static func statusSentence(for failure: Error) -> LocalizedStringResource {
        if case RelaySignallingError.refused = failure { return "The relay refused this Mac's registration" }
        if ErrorReportFilter.isSecureConnectionFailure(failure as NSError) {
            return "Secure connection to the relay failed; check for a VPN or proxy and the Mac's date and time"
        }
        return "Relay unavailable; retrying"
    }

    /// One request the relay would not take: the registration stays up. The code is the relay's own short identifier; its message can name things.
    private func noteRefusedRequest(code: RelayErrorCode) {
        relayLog.error("the relay refused one request (\(code.rawValue, privacy: .public)); the registration stays up")
        let refusal = RelaySignallingError.refused(code: code, message: "")
        Analytics.failed(refusal, in: .relay, context: Self.refusalContext(refusal, stage: "request"))
    }

    private static func refusalContext(_ error: Error, stage: String) -> [String: String] {
        guard case RelaySignallingError.refused(let code, _) = error else { return [:] }
        return ["relay_code": code.rawValue, "relay_stage": stage]
    }

    /// Registers and then serves the socket until it fails. Returns only by throwing.
    private func register(over connection: RelaySignallingConnection, policy: inout ReconnectPolicy) async throws {
        // Signed per attempt: the proof's timestamp is valid only for minutes, so one proof would go stale after a blip.
        let proof = try? RelayDeviceProof.make(deviceID: device.id, identity: identity)
        if proof == nil {
            onStatus("This Mac could not sign its registration; the relay may refuse it.")
        }

        try await connection.send(.registerHost(
            deviceID: device.id,
            name: device.name,
            protocolVersion: ProtocolInfo.version,
            proof: proof,
            sessionNotices: true
        ))

        let watchdog = SignallingWatchdog()
        let pinger = Task { [onStatus] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(25))
                guard !Task.isCancelled else { return }
                if watchdog.pingDue() {
                    onStatus("The relay stopped answering; registering again")
                    connection.cancel()
                    return
                }
                try? await connection.send(.ping)
            }
        }
        defer { pinger.cancel() }

        var registered = false
        while !Task.isCancelled {
            let message = try await connection.receive()
            watchdog.heard()
            switch message {
            case .registered:
                if !registered {
                    registered = true
                    policy.registered(at: .now)
                    onStatus("Registered with getpeering.app")
                    flush(over: connection)
                }
            case .sessionReady(let session):
                onSession(session)
            case .pong:
                break
            case .error(let code, let message):
                switch RelayErrorDisposition.decide(code: code, registered: registered) {
                case .registrationRefused: throw RelaySignallingError.refused(code: code, message: message)
                case .requestRefused: noteRefusedRequest(code: code)
                }
            case .hostOffline:
                break
            case .sessionEnded(let reason):
                onSessionEnded?(reason)
            case .activityRefused(let reason, let requestId):
                onActivityRefused?(reason, requestId)
            // Not meant for the Mac; ignored rather than refused so a newer relay cannot drop the registration.
            case .peerAddress, .hostPresence, .referral, .relayRemaining:
                break
            }
        }
    }
}

private final class SignallingWatchdog: @unchecked Sendable {
    private let lock = NSLock()
    private var liveness = SignallingLiveness()

    func heard() { lock.withLock { liveness.heard() } }
    func pingDue() -> Bool { lock.withLock { liveness.pingDue() } }
}
