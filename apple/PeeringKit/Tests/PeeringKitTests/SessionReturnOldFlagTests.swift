import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

/// What the reconnecting screen says began a reconnect, held against what it said while the app kept a flag for the return: set by `SessionModel.enteringForeground()`, cleared by the session's screen.
@Suite("A return from the background, as the lifecycle tells it against the flag the app kept")
struct SessionReturnOldFlagTests {
    typealias Walk = SessionReturnWalk
    typealias Script = SessionLifecycleScript

    /// The two places the lifecycle answers differently, both on purpose.
    enum Difference: Hashable {
        /// A session found dead in the moment between the app coming to the front and its return being handled is one that ended while away. The flag was read as the app came to the front, when the session still looked ready, so the same drop was a drop in use or a return by which of the two arrived first.
        case aDropFoundAsTheAppComesBack
        /// A Retry of a Mac given up on is a plain redial. The flag stayed set when a return dialled nothing or gave up, since no screen was up to clear it, and made the next Retry a return.
        case aRetryAfterTheReturnWasOver
    }

    static func difference(_ disagreement: Walk.Disagreement) -> Difference? {
        switch (disagreement.flagSays, disagreement.lifecycleSays) {
        case (.dropped, .reopened) where disagreement.wasBeforeTheReturnWasHandled: .aDropFoundAsTheAppComesBack
        case (.reopened, .dropped) where disagreement.flagOutlivedItsReturn: .aRetryAfterTheReturnWasOver
        default: nil
        }
    }

    /// Everything that can happen to a session, with the ways the app comes back in place of a bare return: at once, or after its moment for the local network, with or without something happening in that moment.
    static let steps: [(name: String, run: @Sendable (inout Walk) -> Void)] = {
        let appSteps: Set<String> = ["to the background", "returned", "returned out of reach"]
        var steps: [(name: String, run: @Sendable (inout Walk) -> Void)] = SessionLifecycleOldFlagsTests.steps
            .filter { !appSteps.contains($0.name) }
            .map { step in (step.name, { $0.happens(step.run) }) }
        steps.append(("to the background", { $0.goesToTheBackground() }))
        steps.append(("returned at once", { $0.returnsAtOnce(canDialNow: true) }))
        steps.append(("returned at once, out of reach", { $0.returnsAtOnce(canDialNow: false) }))
        steps.append(("returned after the grace", { $0.returnsAfterTheGrace(canDialNow: true) }))
        steps.append(("returned after the grace, out of reach", { $0.returnsAfterTheGrace(canDialNow: false) }))
        steps.append(("found dead in the grace", { $0.returnsAfterTheGrace(canDialNow: true) { $0.fails(.transport, after: 0.2) } }))
        steps.append(("timer in the grace", { $0.returnsAfterTheGrace(canDialNow: true) { $0.timerFires() } }))
        return steps
    }()

    /// What a walk came across, so a walk that went nowhere cannot pass for one that found nothing wrong.
    struct Seen {
        var count = 0
        var looks = 0
        var differences: Set<Difference> = []
    }

    private static func walk(from walk: Walk, trail: String, depth: Int, seen: inout Seen) {
        seen.count += 1
        guard depth > 0 else {
            seen.looks += walk.looks
            for disagreement in walk.disagreements {
                guard let difference = difference(disagreement) else {
                    Issue.record("after \(trail): the flag said \(String(describing: disagreement.flagSays)), the lifecycle \(String(describing: disagreement.lifecycleSays))")
                    continue
                }
                seen.differences.insert(difference)
            }
            return
        }
        for step in steps {
            var next = walk
            step.run(&next)
            Self.walk(from: next, trail: trail + ", " + step.name, depth: depth - 1, seen: &seen)
        }
    }

    @Test(
        "every reconnect within three events of each scripted episode is told as the flag told it, but for the two named differences",
        arguments: [true, false]
    )
    func everyReconnectIsToldAsTheFlagToldIt(screenLooksWhileAway: Bool) {
        var seen = Seen()
        for start in SessionLifecycleOldFlagsTests.starts {
            Self.walk(from: Walk(start.session, looksWhileAway: screenLooksWhileAway), trail: start.name, depth: 3, seen: &seen)
        }
        #expect(seen.differences == [.aDropFoundAsTheAppComesBack, .aRetryAfterTheReturnWasOver])
        #expect(seen.count > 100_000)
        #expect(seen.looks > 100_000)
    }

    @Test("a session iOS closed while away, first seen on the return, is reopened either way", arguments: [true, false])
    func aSessionClosedWhileAwayIsReopened(dialsAtOnce: Bool) {
        var walk = Walk(.heldWhileAway(), looksWhileAway: false)
        if dialsAtOnce { walk.returnsAtOnce(canDialNow: true) } else { walk.returnsAfterTheGrace(canDialNow: true) }
        #expect(walk.origins.byFlag == .reopened)
        #expect(walk.origins.byLifecycle == .reopened)
        #expect(walk.disagreements.isEmpty)
    }

    @Test("a return that finds a wait it may not cut short is reopened either way, through the resume that follows")
    func aReturnOutOfReachIsReopened() {
        var walk = Walk(.ready(), looksWhileAway: false)
        walk.goesToTheBackground()
        walk.happens { $0.fails(after: 5) }
        walk.returnsAtOnce(canDialNow: false)
        walk.happens { $0.timerFires() }
        #expect(walk.session.lifecycle.currentDial?.intent == .resume)
        #expect(walk.origins.byFlag == .reopened)
        #expect(walk.origins.byLifecycle == .reopened)
    }

    @Test("a drop in front of the person is dropped either way, also when the session had been put back by a return")
    func aDropInUseIsDropped() {
        var walk = Walk(.heldWhileAway(), looksWhileAway: true)
        walk.returnsAtOnce(canDialNow: true)
        walk.happens { $0.reachesReady() }
        #expect(walk.origins.byLifecycle == nil)

        walk.happens { $0.fails(after: 60) }
        #expect(walk.origins.byFlag == .dropped)
        #expect(walk.origins.byLifecycle == .dropped)
        #expect(walk.disagreements.isEmpty)
    }

    @Test("named difference: a session found dead as the app comes back ended while away, where the flag had already read it as up")
    func aDropFoundAsTheAppComesBack() {
        var walk = Walk(.ready(), looksWhileAway: true)
        walk.goesToTheBackground()
        walk.returnsAfterTheGrace(canDialNow: true) { $0.fails(.transport, after: 0.2) }
        #expect(walk.disagreements.map(Self.difference) == [.aDropFoundAsTheAppComesBack])
        #expect(walk.origins.byFlag == .dropped)
        #expect(walk.origins.byLifecycle == .reopened)
    }

    @Test("named difference: a Retry after a return that dialled nothing is a plain redial, where the flag left set made it a return")
    func aRetryAfterAReturnThatDialledNothing() {
        var walk = Walk(.gaveUp(), looksWhileAway: true)
        walk.goesToTheBackground()
        walk.returnsAtOnce(canDialNow: false)
        walk.happens { $0.send(.retryPressed, after: 400) }
        #expect(walk.disagreements.map(Self.difference) == [.aRetryAfterTheReturnWasOver])
        #expect(walk.origins.byFlag == .reopened)
        #expect(walk.origins.byLifecycle == .dropped)
    }

    @Test("named difference: a Retry after a return that gave up is a plain redial, where the flag left set made it a return")
    func aRetryAfterAReturnThatGaveUp() {
        var walk = Walk(.heldWhileAway(), looksWhileAway: true)
        walk.returnsAtOnce(canDialNow: true)
        #expect(walk.origins.byLifecycle == .reopened)
        walk.happens { $0.send(.reconnectWindowChecked, after: 200) }
        #expect(walk.session.lifecycle.hasGivenUpResuming)
        walk.happens { $0.send(.retryPressed, after: 1) }
        #expect(walk.disagreements.map(Self.difference) == [.aRetryAfterTheReturnWasOver])
        #expect(walk.origins.byFlag == .reopened)
        #expect(walk.origins.byLifecycle == .dropped)
    }
}
