import Foundation
import Testing

@testable import RemoteCore

@Suite("When the Mac may send the next video frame")
struct VideoDeliveryGateTests {
    /// The black screen after a move to the control channel: a send still finishing on the old lane released the hold, and the keyframe went ahead of its description.
    @Test("a send from before a lane move cannot release frames ahead of the new description")
    func staleSendCannotReleaseTheDescriptionHold() throws {
        var gate = VideoDeliveryGate()
        gate.restart(.attached)
        let description = gate.generation
        let released = gate.descriptionWritten(generation: description)
        #expect(released)
        let oldLaneSendBegun = gate.beginSend(isKeyframe: false)
        let oldLaneSend = try #require(oldLaneSendBegun)

        gate.restart(.movedToControl)
        let finished = gate.sendFinished(generation: oldLaneSend, isKeyframe: false)

        #expect(finished == nil)
        #expect(gate.mayStartSend == false, "still held for the control channel's description")
    }

    @Test("frames go once the current description is written")
    func descriptionReleasesTheHold() {
        var gate = VideoDeliveryGate()
        gate.restart(.movedToControl)

        let released = gate.descriptionWritten(generation: gate.generation)
        #expect(released)
        #expect(gate.mayStartSend)
    }

    @Test("a description written for an earlier generation releases nothing")
    func staleDescriptionReleasesNothing() {
        var gate = VideoDeliveryGate()
        gate.restart(.attached)
        let first = gate.generation
        gate.restart(.describedAnew)

        let released = gate.descriptionWritten(generation: first)
        #expect(released == false)
        #expect(gate.mayStartSend == false)
    }

    @Test("every restart but a departure owes a keyframe, and only those that change decoder wait for a description",
          arguments: VideoDeliveryGate.Restart.allCases)
    func restartRules(_ reason: VideoDeliveryGate.Restart) {
        var gate = VideoDeliveryGate()
        gate.restart(reason)

        switch reason {
        case .attached, .describedAnew, .movedToControl:
            #expect(gate.owesKeyframe)
            #expect(gate.mayStartSend == false)
        case .returnedToPreferredLane:
            #expect(gate.owesKeyframe)
            #expect(gate.mayStartSend)
        case .detached:
            #expect(gate.owesKeyframe == false)
            #expect(gate.mayStartSend)
        }
    }

    @Test("every restart starts a new generation")
    func restartsAdvanceTheGeneration() {
        var gate = VideoDeliveryGate()
        var seen: Set<Int> = [gate.generation]
        for reason in VideoDeliveryGate.Restart.allCases {
            gate.restart(reason)
            seen.insert(gate.generation)
        }
        #expect(seen.count == VideoDeliveryGate.Restart.allCases.count + 1)
    }

    @Test("while a keyframe is owed deltas are discarded and the keyframe settles the debt")
    func keyframeSettlesTheDebt() {
        var gate = VideoDeliveryGate()
        gate.restart(.attached)

        let deltaBefore = gate.admit(isKeyframe: false)
        let keyframe = gate.admit(isKeyframe: true)
        let deltaAfter = gate.admit(isKeyframe: false)

        #expect(deltaBefore == .discard)
        #expect(keyframe == .send)
        #expect(deltaAfter == .send)
    }

    @Test("a lost frame owes a keyframe without touching the send in flight")
    func lostFrameKeepsTheSendInFlight() throws {
        var gate = VideoDeliveryGate()
        gate.restart(.returnedToPreferredLane)
        _ = gate.admit(isKeyframe: true)
        let sendBegun = gate.beginSend(isKeyframe: false)
        let send = try #require(sendBegun)
        let generation = gate.generation

        gate.requireKeyframe()

        #expect(gate.generation == generation)
        let finished = gate.sendFinished(generation: send, isKeyframe: false)
        #expect(finished != nil)
        let delta = gate.admit(isKeyframe: false)
        #expect(delta == .discard)
    }

    @Test("one item at a time: a second send waits for the first")
    func oneSendAtATime() throws {
        var gate = VideoDeliveryGate()
        let firstBegun = gate.beginSend(isKeyframe: false)
        let first = try #require(firstBegun)

        let second = gate.beginSend(isKeyframe: false)
        #expect(second == nil)
        _ = gate.sendFinished(generation: first, isKeyframe: false)
        let third = gate.beginSend(isKeyframe: false)
        #expect(third != nil)
    }

    @Test("a send that had nothing to put on the wire frees the gate, unless a restart already did")
    func abandonedSend() throws {
        var gate = VideoDeliveryGate()
        let sendBegun = gate.beginSend(isKeyframe: nil)
        let send = try #require(sendBegun)
        gate.abandonSend(generation: send)
        #expect(gate.mayStartSend)

        let staleBegun = gate.beginSend(isKeyframe: nil)
        let stale = try #require(staleBegun)
        gate.restart(.movedToControl)
        gate.abandonSend(generation: stale)
        #expect(gate.mayStartSend == false, "the hold for the new description stays")
    }

    @Test("a keyframe ask held while one was going out falls due when it lands, if a keyframe is still owed")
    func heldAskFallsDue() throws {
        var gate = VideoDeliveryGate()
        gate.restart(.returnedToPreferredLane)
        let keyframeBegun = gate.beginSend(isKeyframe: true)
        let keyframe = try #require(keyframeBegun)
        let asksNow = gate.shouldAskForKeyframe()
        #expect(asksNow == false)

        let finished = gate.sendFinished(generation: keyframe, isKeyframe: true)

        #expect(finished?.keyframeAskDue == true)
    }

    @Test("a held ask is not due once the keyframe debt is already settled")
    func heldAskNotDueWhenSettled() throws {
        var gate = VideoDeliveryGate()
        gate.restart(.returnedToPreferredLane)
        _ = gate.admit(isKeyframe: true)
        let keyframeBegun = gate.beginSend(isKeyframe: true)
        let keyframe = try #require(keyframeBegun)
        _ = gate.shouldAskForKeyframe()

        let finished = gate.sendFinished(generation: keyframe, isKeyframe: true)

        #expect(finished?.keyframeAskDue == false)
    }

    @Test("a restart forgets a keyframe ask held for the previous generation")
    func restartForgetsHeldAsk() {
        var gate = VideoDeliveryGate()
        _ = gate.beginSend(isKeyframe: true)
        _ = gate.shouldAskForKeyframe()

        gate.restart(.attached)

        let asksNow = gate.shouldAskForKeyframe()
        #expect(asksNow)
    }
}
