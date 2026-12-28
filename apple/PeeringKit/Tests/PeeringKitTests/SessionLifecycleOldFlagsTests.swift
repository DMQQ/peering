import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

/// The three answers the app derives from its flags today, written down as it computes them, to hold the lifecycle's own answers against.
struct SessionLifecycleOldFlags: Equatable {
    var isLive: Bool
    var isResumingAfterDrop: Bool
    var isBeingPutBack: Bool

    init(
        phase: ClientSession.Phase, hasBeenReady: Bool, userEndedDeliberately: Bool, hasGivenUpResuming: Bool, isReconnecting: Bool,
        isComingBack: Bool
    ) {
        // `SessionResume.isUnderWay`, which the app asked before the lifecycle answered it. A failure with nothing armed was not being put back.
        let isPutBackInThisPhase = switch phase {
        case .idle, .connecting, .handshaking, .confirming, .ready: true
        case .failed, .disconnected: isReconnecting
        }
        isResumingAfterDrop = hasBeenReady && !userEndedDeliberately && !hasGivenUpResuming && isPutBackInThisPhase
        // apple/Peering/Session/MacSession+Resume.swift:22-25
        isBeingPutBack = phase != .ready && !userEndedDeliberately && (isResumingAfterDrop || isComingBack)
        // apple/Peering/Session/MacSession+Derived.swift:6
        isLive = phase.holdsSession || (hasBeenReady && isReconnecting)
    }

    /// The old logic run over the lifecycle's own facts and the phase the app holds beside it.
    init(oldLogicOver session: SessionLifecycleScript) {
        let lifecycle = session.lifecycle
        self.init(
            phase: session.phaseUnderOldFlags, hasBeenReady: lifecycle.hasBeenReady, userEndedDeliberately: lifecycle.userEndedDeliberately,
            hasGivenUpResuming: lifecycle.hasGivenUpResuming, isReconnecting: lifecycle.isReconnecting, isComingBack: lifecycle.isComingBack
        )
    }

    init(derivedBy lifecycle: SessionLifecycle) {
        isLive = lifecycle.isLive
        isResumingAfterDrop = lifecycle.isResumingAfterDrop
        isBeingPutBack = lifecycle.isBeingPutBack
    }
}

@Suite("The lifecycle's answers against the flag logic the app runs today")
struct SessionLifecycleOldFlagsTests {
    typealias Script = SessionLifecycleScript

    /// The four places the lifecycle answers differently on purpose. The third is about `isBeingPutBack` alone, the others about `isLive` alone.
    enum Difference: Hashable {
        /// A dial counts as an open Mac from the moment it is made. The old flags waited for the wire's first phase, so for one turn a Mac being dialled was no open Mac.
        case aDialIsOpenBeforeItsFirstPhase
        /// A Mac that said it is stopping, or a spent allowance, ends the session at once. The old flags kept it an open Mac until the failure that follows arrived.
        case aStopIsTheEndBeforeItsFailure
        /// A dial the comeback watch makes is quiet. The old flags said the session was being put back for the length of each one, which took the screen back to reconnecting every few seconds.
        case aComebackDialIsQuiet
        /// A dial the comeback watch makes is no open Mac until it arrives or needs a code confirmed: no tab, no slot, and a tap on that Mac dials afresh. The old flags counted it from its wire's first phase.
        case aComebackDialIsNoOpenMac
    }

    /// A set, because a comeback dial that has reported differs in two ways at once.
    static func differences(in session: Script) -> Set<Difference> {
        switch session.lifecycle.state {
        case .dialling(let progress, let run) where run.comebackSince != nil:
            // Before its first phase the old flags did not count it either, and with a code on screen both do.
            return progress == .reaching || progress == .securing ? [.aComebackDialIsQuiet, .aComebackDialIsNoOpenMac] : [.aComebackDialIsQuiet]
        case .dialling(.starting, _):
            return [.aDialIsOpenBeforeItsFirstPhase]
        case .ended(.byMac, _, _) where session.phaseUnderOldFlags.holdsSession,
             .ended(.allowanceSpent, _, _) where session.phaseUnderOldFlags.holdsSession:
            return [.aStopIsTheEndBeforeItsFailure]
        default:
            return []
        }
    }

    /// What is wrong with the session as it stands: an answer that differs from the old logic other than by a named difference, or a combination of flags that describes nothing.
    static func problems(in session: Script) -> [String] {
        let lifecycle = session.lifecycle
        var expected = SessionLifecycleOldFlags(oldLogicOver: session)
        for difference in differences(in: session) {
            switch difference {
            case .aDialIsOpenBeforeItsFirstPhase: expected.isLive = true
            case .aStopIsTheEndBeforeItsFailure: expected.isLive = false
            case .aComebackDialIsQuiet: expected.isBeingPutBack = false
            case .aComebackDialIsNoOpenMac: expected.isLive = false
            }
        }
        var problems: [String] = []
        if SessionLifecycleOldFlags(derivedBy: lifecycle) != expected { problems.append("answers differ from the old logic") }
        if !session.timerAgreesWithState { problems.append("the timer and the state disagree") }
        if session.timerWasMisused { problems.append("a wait was asked for twice, or cancelled with none running") }
        if lifecycle.isReconnecting != (lifecycle.nextReconnectAt != nil || lifecycle.state.isHeldWait) {
            problems.append("a redial is owed with neither a wait running nor one held")
        }
        if lifecycle.hasGivenUpResuming, lifecycle.isComingBack || lifecycle.isReconnecting { problems.append("given up, yet coming back") }
        if lifecycle.userEndedDeliberately, lifecycle.isLive || lifecycle.isBeingPutBack || lifecycle.isReconnecting {
            problems.append("ended on purpose, yet open or being put back")
        }
        if lifecycle.isBeingPutBack, lifecycle.currentDial == nil, !lifecycle.isReconnecting { problems.append("being put back by nothing") }
        return problems
    }

    static func check(_ session: Script, after trail: String) {
        let problems = problems(in: session)
        guard !problems.isEmpty else { return }
        Issue.record("after \(trail): \(problems.joined(separator: "; ")). \(session.lifecycle.state), phase \(session.phaseUnderOldFlags)")
    }

    /// Every event a session can meet, as steps that keep the script's phase and timer in step with it.
    static let steps: [(name: String, run: @Sendable (inout Script) -> Void)] = [
        ("opened", { $0.send(.opened(takingOver: false), after: 1) }),
        ("taken over", { $0.send(.opened(takingOver: true), after: 1) }),
        ("restored", { $0.send(.restoredAtLaunch, after: 1) }),
        ("handed over", { $0.send(.handedOver, after: 1) }),
        ("connecting", { $0.wire(.connecting, after: 1) }),
        ("confirming", { $0.wire(.confirming(code: "123456"), after: 1) }),
        ("ready", { $0.wire(.ready, after: 1) }),
        ("failed", { $0.fails(.transport, after: 1) }),
        ("failed for good", { $0.fails(.protocolMismatch, after: 1) }),
        ("dropped quickly", { $0.fails(.unresponsive, ran: 20, picture: 5, after: 1) }),
        ("disconnected", { $0.wire(.disconnected, after: 1) }),
        ("an old wire failed", { $0.fails(.transport, dial: $0.lifecycle.dialNumber - 1, after: 1) }),
        ("dial unavailable", { $0.send(.dialUnavailable, after: 1) }),
        ("person ended", { $0.send(.personEnded, after: 1) }),
        ("app ended", { $0.send(.appEndedSession, after: 1) }),
        ("Mac asked to stop", { $0.send(.macAskedToStop, after: 1) }),
        ("allowance spent", { $0.send(.allowanceSpent, after: 1) }),
        ("to the background", { $0.send(.appEnteredBackground, after: 1) }),
        ("returned", { $0.send(.appReturned(canDialNow: true), after: 1) }),
        ("returned out of reach", { $0.send(.appReturned(canDialNow: false), after: 1) }),
        ("timer", { $0.timerFires() }),
        ("reachability", { $0.send(.reachabilityChanged(canDialNow: true), after: 1) }),
        ("retry", { $0.send(.retryPressed, after: 1) }),
        ("window, much later", { $0.send(.reconnectWindowChecked, after: 200) }),
    ]

    static let starts: [(name: String, session: Script)] = [
        ("untouched", Script()), ("opening", .opening()), ("ready", .ready()), ("waiting after a drop", .waitingAfterDrop()),
        ("gave up", .gaveUp()), ("restoring", .restoring()), ("waiting after a failed restore", .waitingAfterFailedRestore()),
        ("held while away", .heldWhileAway()), ("ended by the person", .endedByPerson()),
    ]

    /// What a walk came across, so a walk that went nowhere cannot pass for one that found nothing wrong.
    struct Seen {
        var states: Set<String> = []
        var differences: Set<Difference> = []
        var count = 0
    }

    private static func walk(from session: Script, trail: String, depth: Int, seen: inout Seen) {
        check(session, after: trail)
        seen.count += 1
        seen.states.insert(session.lifecycle.state.name)
        seen.differences.formUnion(differences(in: session))
        guard depth > 0 else { return }
        for step in steps {
            var next = session
            step.run(&next)
            walk(from: next, trail: trail + ", " + step.name, depth: depth - 1, seen: &seen)
        }
    }

    @Test("every state within three events of each scripted episode answers as the old flags would, but for the four named differences")
    func everyReachableStateAgreesWithTheOldFlags() {
        var seen = Seen()
        for start in Self.starts {
            Self.walk(from: start.session, trail: start.name, depth: 3, seen: &seen)
        }
        #expect(seen.states == ["idle", "dialling", "ready", "waiting armed", "waiting held", "gave up", "ended"])
        #expect(seen.differences == [
            .aDialIsOpenBeforeItsFirstPhase, .aStopIsTheEndBeforeItsFailure, .aComebackDialIsQuiet, .aComebackDialIsNoOpenMac,
        ])
        #expect(seen.count > 100_000)
    }

    @Test("named difference: a dial is an open Mac from the moment it is made, where the old flags waited for its first phase")
    func aDialIsOpenBeforeItsFirstPhase() {
        let session = Script.opening()
        #expect(Self.differences(in: session) == [.aDialIsOpenBeforeItsFirstPhase])
        #expect(SessionLifecycleOldFlags(oldLogicOver: session).isLive == false)
        #expect(session.lifecycle.isLive)
    }

    @Test("named difference: a Mac that said it is stopping is over at once, where the old flags kept it open until its failure arrived")
    func aStopIsTheEndBeforeItsFailure() {
        var session = Script.ready()
        session.send(.macAskedToStop)
        #expect(Self.differences(in: session) == [.aStopIsTheEndBeforeItsFailure])
        #expect(SessionLifecycleOldFlags(oldLogicOver: session).isLive == true)
        #expect(!session.lifecycle.isLive)
        session.fails(.hostClosed)
        #expect(Self.differences(in: session).isEmpty)
        #expect(SessionLifecycleOldFlags(oldLogicOver: session) == SessionLifecycleOldFlags(derivedBy: session.lifecycle))
    }

    @Test("named difference: a dial the comeback watch makes is quiet, where the old flags said the session was being put back for each one")
    func aComebackDialIsQuiet() {
        var session = Script.gaveUp()
        session.timerFires()
        session.wire(.connecting)
        #expect(Self.differences(in: session) == [.aComebackDialIsQuiet, .aComebackDialIsNoOpenMac])
        #expect(SessionLifecycleOldFlags(oldLogicOver: session).isBeingPutBack == true)
        #expect(!session.lifecycle.isBeingPutBack)
        session.fails(.timedOut)
        #expect(Self.differences(in: session).isEmpty)
        #expect(SessionLifecycleOldFlags(oldLogicOver: session) == SessionLifecycleOldFlags(derivedBy: session.lifecycle))
    }
}

extension SessionLifecycleOldFlagsTests {
    @Test("named difference: a dial the comeback watch makes is no open Mac until it arrives, where the old flags counted it from its first phase")
    func aComebackDialIsNoOpenMac() {
        var session = Script.gaveUp()
        session.timerFires()
        #expect(Self.differences(in: session) == [.aComebackDialIsQuiet])
        #expect(SessionLifecycleOldFlags(oldLogicOver: session).isLive == false)
        session.wire(.connecting)
        #expect(Self.differences(in: session).contains(.aComebackDialIsNoOpenMac))
        #expect(SessionLifecycleOldFlags(oldLogicOver: session).isLive == true)
        #expect(!session.lifecycle.isLive)
        session.wire(.ready)
        #expect(Self.differences(in: session).isEmpty)
        #expect(SessionLifecycleOldFlags(oldLogicOver: session) == SessionLifecycleOldFlags(derivedBy: session.lifecycle))
    }
}

extension SessionLifecycle.State {
    fileprivate var isHeldWait: Bool {
        if case .waiting(.held, _) = self { return true }
        return false
    }

    fileprivate var name: String {
        switch self {
        case .idle: "idle"
        case .dialling: "dialling"
        case .ready: "ready"
        case .waiting(.armed, _): "waiting armed"
        case .waiting(.held, _): "waiting held"
        case .gaveUp: "gave up"
        case .ended: "ended"
        }
    }
}
