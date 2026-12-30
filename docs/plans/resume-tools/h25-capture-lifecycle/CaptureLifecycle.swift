import Foundation
import RemoteCore

/// The life of the Mac's one capture: which source runs, what comes after it, and when a dead one is built again.
///
/// Pure. Its owner hands it events one at a time, carries out the effects in the order given, and reports each ``Effect/start(_:trigger:)`` and ``Effect/stop`` back when it has finished. One of those is under way at a time: what is asked meanwhile waits for it, and of several asks the newest wins.
public struct CaptureLifecycle: Sendable, Equatable {
    private enum Want: Sendable, Equatable {
        case start(CaptureTrigger, evenIfRunning: Bool)
        case stop
    }

    public private(set) var state: State = .idle
    public private(set) var record = CaptureRecord()
    private var recovery = CaptureRecoveryScheduler()
    private var isWatched = false
    private var want: Want?
    /// Non-nil while a new client may still name its source.
    private var choiceToken: Int?
    private var lingerToken: Int?
    private var lastToken = 0
    /// A frame can come before the start that made it has reported back.
    private var frameCameEarly = false
    /// From a rebuild's start until something runs again, its replacement included.
    private var isRebuilding = false

    public init() {}

    /// - Parameter fallback: the source this Mac shows when nobody chose one.
    public mutating func handle(_ event: Event, at now: TimeInterval, default fallback: CaptureSource) -> [Effect] {
        switch event {
        case .viewerAttached(let mustRestart):
            return viewerAttached(mustRestart: mustRestart) + proceed(fallback)
        case .choiceTimeOver(let token):
            if choiceToken == token { choiceToken = nil }
            return proceed(fallback)
        case .sourceNamed(let source):
            record.choose(source)
            choiceToken = nil
            return proceed(fallback)
        case .switchAsked(let source):
            record.choose(source)
            choiceToken = nil
            if isWatched { wantStart(.sourceSwitch) }
            return proceed(fallback)
        case .applicationWindowsChanged(let source):
            if isWatched, record.live == source { wantStart(.rebuild, evenIfRunning: true) }
            return proceed(fallback)
        case .viewersLeft(let keepsCapturing):
            return viewersLeft(keepsCapturing: keepsCapturing) + proceed(fallback)
        case .lingerOver(let token):
            guard lingerToken == token else { return [] }
            lingerToken = nil
            want = .stop
            return proceed(fallback)
        case .started: return started() + proceed(fallback)
        case .startRefused: return startRefused(fallback) + proceed(fallback)
        case .startFailed(let holds, let gone):
            return startFailed(pipelineHoldsSource: holds, sourceGone: gone, at: now, fallback) + proceed(fallback)
        case .stopped: return stopped() + proceed(fallback)
        case .frameDelivered: return frameDelivered(at: now)
        case .captureBroke(let cause): return captureBroke(cause, at: now)
        case .rebuildDue(let token):
            guard recovery.attemptStarted(token), isWatched else { return [] }
            wantStart(.rebuild, evenIfRunning: true)
            return proceed(fallback)
        case .shutDown:
            record.reset()
            recovery.reset()
            (isWatched, choiceToken, lingerToken) = (false, nil, nil)
            want = .stop
            return proceed(fallback)
        }
    }

    private var isBusy: Bool {
        switch state {
        case .starting, .stopping: true
        case .idle, .awaitingFirstFrame, .capturing, .down: false
        }
    }

    /// By the state, not by the record, which still names a source whose encoder died.
    private func isRunning(_ source: CaptureSource) -> Bool {
        state == .capturing(source) || state == .awaitingFirstFrame(source)
    }

    private mutating func nextToken() -> Int {
        lastToken += 1
        return lastToken
    }

    /// A start that must happen stays one when a lesser ask follows it.
    private mutating func wantStart(_ trigger: CaptureTrigger, evenIfRunning: Bool = false) {
        var must = evenIfRunning
        if case .start(_, let already)? = want { must = must || already }
        want = .start(trigger, evenIfRunning: must)
    }

    /// Begins what is wanted, once nothing is under way.
    private mutating func proceed(_ fallback: CaptureSource) -> [Effect] {
        guard !isBusy, let next = want else { return [] }
        switch next {
        case .stop:
            want = nil
            guard state != .idle else { return [] }
            state = .stopping
            return [.endFirstFrameWatch, .stop]
        case .start(let trigger, let evenIfRunning):
            guard choiceToken == nil else { return [] }
            want = nil
            let target = trigger == .rebuild ? record.rebuildTarget(default: fallback) : record.attachTarget(default: fallback)
            guard !isRunning(target) || evenIfRunning else { return [.requestKeyframe] }
            return begin(target, trigger)
        }
    }

    private mutating func begin(_ source: CaptureSource, _ trigger: CaptureTrigger) -> [Effect] {
        state = .starting(source, trigger: trigger)
        frameCameEarly = false
        if trigger == .rebuild { isRebuilding = true }
        return [.start(source, trigger: trigger)]
    }
}

// MARK: - Who is watching

extension CaptureLifecycle {
    /// A client attaching asks for a fresh start, so the count of failed rebuilds begins again.
    private mutating func viewerAttached(mustRestart: Bool) -> [Effect] {
        isWatched = true
        lingerToken = nil
        recovery.reset()
        if state == .down(rebuildScheduled: true) { state = .down(rebuildScheduled: false) }
        wantStart(.attach, evenIfRunning: mustRestart)
        guard !record.hasChoice else { return [] }
        // Starting the default at once showed a desktop that was replaced a moment later.
        let token = nextToken()
        choiceToken = token
        return [.awaitChoice(token: token)]
    }

    private mutating func viewersLeft(keepsCapturing: Bool) -> [Effect] {
        isWatched = false
        choiceToken = nil
        record.forgetChoice()
        guard keepsCapturing else {
            want = .stop
            return []
        }
        want = nil
        let token = nextToken()
        lingerToken = token
        return [.linger(token: token)]
    }
}

// MARK: - What a start or a stop came to

extension CaptureLifecycle {
    private mutating func started() -> [Effect] {
        guard case .starting(let source, let trigger) = state else { return [] }
        record.started(source)
        var effects: [Effect] = [.sourceChanged(source)]
        if frameCameEarly {
            state = .capturing(source)
        } else {
            state = .awaitingFirstFrame(source)
            effects.append(.watchForFirstFrame(source))
        }
        if trigger != .sourceSwitch { effects.append(.requestKeyframe) }
        if isRebuilding {
            isRebuilding = false
            effects.append(.rebuilt(recovery.attemptSucceeded()))
        }
        return effects
    }

    /// What ran before runs on. With nothing running, the Mac's own choice is shown instead.
    private mutating func startRefused(_ fallback: CaptureSource) -> [Effect] {
        guard case .starting(let source, _) = state else { return [] }
        record.refused(source)
        if let live = record.live {
            state = .capturing(live)
            return [.requestKeyframe]
        }
        state = .down(rebuildScheduled: false)
        return source == fallback ? [] : begin(fallback, .fallback)
    }

    private mutating func startFailed(
        pipelineHoldsSource: Bool, sourceGone: Bool, at now: TimeInterval, _ fallback: CaptureSource
    ) -> [Effect] {
        guard case .starting(let source, let trigger) = state else { return [] }
        let replacement = record.startFailed(
            source, trigger: trigger, pipelineHoldsSource: pipelineHoldsSource, sourceGone: sourceGone, default: fallback
        )
        let effects: [Effect] = pipelineHoldsSource ? [] : [.sourceChanged(nil)]
        state = record.live.map(State.capturing) ?? .down(rebuildScheduled: false)
        // Something newer was asked for, and it starts next.
        guard want == nil else { return effects }
        if let replacement { return effects + begin(replacement, .fallback) }
        guard isRebuilding else { return effects }
        isRebuilding = false
        return effects + recover(from: .startFailed, at: now)
    }

    private mutating func stopped() -> [Effect] {
        guard state == .stopping else { return [] }
        record.lost()
        state = .idle
        isRebuilding = false
        return [.sourceChanged(nil)]
    }
}

// MARK: - While it runs

extension CaptureLifecycle {
    private mutating func frameDelivered(at now: TimeInterval) -> [Effect] {
        var effects: [Effect] = []
        switch state {
        case .awaitingFirstFrame(let source):
            state = .capturing(source)
            effects = [.endFirstFrameWatch]
        case .starting: frameCameEarly = true
        case .idle, .capturing, .down, .stopping: break
        }
        if recovery.frameDelivered(at: now) { effects.append(.restored) }
        return effects
    }

    private mutating func captureBroke(_ cause: CaptureRecoveryBudget.Cause, at now: TimeInterval) -> [Effect] {
        switch cause {
        case .streamStopped:
            record.lost()
        case .displaysChanged:
            // One that killed the stream has already said so.
            if record.isLive { return [] }
        case .wokeFromSleep:
            // The stream may be dead behind a source that still looks current; with nobody watching it is only forgotten.
            if !isWatched { record.lost() }
        case .encoderFailed, .startFailed: break
        }
        guard isWatched else {
            if !isBusy, state != .idle, !record.isLive { state = .down(rebuildScheduled: false) }
            return []
        }
        return recover(from: cause, at: now)
    }

    private mutating func recover(from cause: CaptureRecoveryBudget.Cause, at now: TimeInterval) -> [Effect] {
        switch recovery.plan(for: cause, at: now) {
        case .alreadyScheduled:
            return []
        case .giveUp(let attempts):
            if !isBusy { state = .down(rebuildScheduled: false) }
            return [.endFirstFrameWatch, .gaveUp(attempts: attempts)]
        case .schedule(let delay, let token):
            if !isBusy { state = .down(rebuildScheduled: true) }
            return [.endFirstFrameWatch, .scheduleRebuild(after: delay, token: token)]
        }
    }
}
