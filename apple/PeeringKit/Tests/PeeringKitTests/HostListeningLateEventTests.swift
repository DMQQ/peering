import Testing

@testable import PeeringKit

/// What a server reports after it is no longer the current one, and the four bugs that were each an instance of the state being set by hand.
struct HostListeningLateEventTests {
    private typealias Machine = HostListening<String>

    private static let takingDown = Machine.takingDown

    @Test func anEventTheMachineKeepsNoStateForIsAppliedFromTheCurrentServer() {
        var (machine, generation) = Machine.listening()
        #expect(machine.handle(.server(.other, of: generation, outlivesItsServer: false)) == [.apply])
        #expect(machine.handle(.server(.other, of: generation, outlivesItsServer: true)) == [.apply])
    }

    @Test func aLateEventIsAppliedOnlyIfItOutlivesItsServer() {
        var (machine, generation) = Machine.listening()
        _ = machine.handle(.stopAsked)
        #expect(machine.handle(.server(.other, of: generation, outlivesItsServer: true)) == [.apply])
        #expect(machine.handle(.server(.other, of: generation, outlivesItsServer: false)) == [.ignoreLate])
        _ = machine.handle(.tornDown)
        #expect(machine.handle(.server(.other, of: generation, outlivesItsServer: true)) == [.apply])
        #expect(machine.handle(.server(.other, of: generation, outlivesItsServer: false)) == [.ignoreLate])
    }

    @Test func aLateListenerFailureIsAppliedForItsLogLineAndTakesNothingDown() {
        var (machine, old) = Machine.listening()
        _ = machine.handle(.stopAsked)
        _ = machine.handle(.tornDown)
        _ = machine.handle(.startAsked(permitted: true))
        let current = old + 1
        _ = machine.handle(.server(.listenerReady(port: 7000), of: current, outlivesItsServer: false))

        #expect(machine.handle(.server(.listenerFailed("port lost"), of: old, outlivesItsServer: true)) == [.apply])
        #expect(machine.state == .listening(current, port: 7000))
    }

    /// The coordinator's failures come in as its server's events. Raised by the host itself they showed as a failed status after Stop, with nothing up.
    @Test func aFailureAStoppedServersCoordinatorRaisesIsLateAndShowsNothing() {
        var (machine, old) = Machine.listening()
        _ = machine.handle(.stopAsked)
        #expect(machine.handle(.server(.problem("capture broke"), of: old, outlivesItsServer: false)) == [.ignoreLate])
        _ = machine.handle(.tornDown)
        #expect(machine.handle(.server(.problem("capture broke"), of: old, outlivesItsServer: false)) == [.ignoreLate])
        #expect(machine.state == .idle)
        #expect(machine.shown == .idle)
        #expect(machine.handle(.startAsked(permitted: true)) == [.startServer(old + 1)])
    }

    @Test func aFailureTheRunningServersCoordinatorRaisesIsShownUntilTheListenerIsReady() {
        var (machine, generation) = Machine.starting()
        #expect(machine.handle(.server(.problem("capture broke"), of: generation, outlivesItsServer: false)) == [.apply])
        #expect(machine.shown == .failed("capture broke"))
    }

    // MARK: - What a session asked for

    @Test func whatASessionAskedForIsCarriedOutWhileItsServerIsTheOneRunning() {
        let (starting, first) = Machine.starting()
        #expect(starting.isCurrent(first))
        let (listening, generation) = Machine.listening(clients: ["phone"])
        #expect(listening.isCurrent(generation))
    }

    /// Privacy mode or a new display asked for by a session of a server since stopped would be turned on with no ending left to undo it.
    @Test func whatASessionAskedForIsDroppedOnceItsServerIsBeingTakenDown() {
        var (machine, generation) = Machine.listening(clients: ["phone"])
        _ = machine.handle(.stopAsked)
        #expect(!machine.isCurrent(generation))
        _ = machine.handle(.tornDown)
        #expect(!machine.isCurrent(generation))
    }

    @Test func whatAnOldServersSessionAskedForIsNotCarriedOutUnderTheNextServer() {
        var (machine, old) = Machine.listening()
        _ = machine.handle(.stopAsked)
        _ = machine.handle(.tornDown)
        _ = machine.handle(.startAsked(permitted: true))
        #expect(!machine.isCurrent(old))
        #expect(machine.isCurrent(old + 1))
    }

    @Test func nothingIsCarriedOutForAServerWhoseListenerDied() {
        var (machine, generation) = Machine.listening()
        _ = machine.handle(.server(.listenerFailed("port lost"), of: generation, outlivesItsServer: true))
        #expect(!machine.isCurrent(generation))
    }

    // MARK: - The four bugs this machine replaces the patches for

    /// A listener that died left its server set, so Start (which begins only with no server) did nothing until relaunch.
    @Test func startWorksAgainAfterTheListenerDied() {
        var (machine, generation) = Machine.listening()
        _ = machine.handle(.server(.listenerFailed("port lost"), of: generation, outlivesItsServer: true))
        _ = machine.handle(.tornDown)
        #expect(machine.currentGeneration == nil)
        #expect(machine.handle(.startAsked(permitted: true)) == [.startServer(generation + 1)])
    }

    /// Stop cancelled the sessions without their disconnects being heard, and the window went on listing phones.
    @Test func stopLeavesNobodyOnTheClientList() {
        var (machine, generation) = Machine.listening(clients: ["phone", "tablet"])
        let effects = machine.handle(.stopAsked)
        #expect(effects.contains(.forgetClients))
        #expect(machine.connectedClients.isEmpty)
        _ = machine.handle(.tornDown)
        _ = machine.handle(.startAsked(permitted: true))
        let effectsOfANewClient = machine.handle(.server(.clientConnected("phone"), of: generation + 1, outlivesItsServer: false))
        #expect(effectsOfANewClient == [.apply])
        #expect(machine.connectedClients == ["phone"])
    }

    /// Stop then Start: the old server's events arrived after the new one was up and were applied to its clients and status.
    @Test func whatAnOldServerReportsLateDoesNotReachTheNewOne() {
        var (machine, old) = Machine.listening(clients: ["phone"])
        _ = machine.handle(.stopAsked)
        _ = machine.handle(.tornDown)
        _ = machine.handle(.startAsked(permitted: true))
        let current = old + 1
        _ = machine.handle(.server(.clientConnected("tablet"), of: current, outlivesItsServer: false))

        #expect(machine.handle(.server(.listenerReady(port: 9999), of: old, outlivesItsServer: false)) == [.ignoreLate])
        #expect(machine.handle(.server(.problem("old trouble"), of: old, outlivesItsServer: false)) == [.ignoreLate])
        #expect(machine.handle(.server(.clientConnected("ghost"), of: old, outlivesItsServer: false)) == [.ignoreLate])
        #expect(machine.handle(.server(.clientDisconnected("tablet"), of: old, outlivesItsServer: false)) == [.ignoreLate])

        #expect(machine.state == .starting(current))
        #expect(machine.connectedClients == ["tablet"])
    }

    /// A listener that could not open dropped only the server: the coordinator and the observers start() had put up stayed, and the next start added a second set.
    @Test func aListenerThatCouldNotOpenTakesDownWhatTheStartPutUp() {
        var (machine, generation) = Machine.starting()
        let effects = machine.handle(.server(.listenerFailed("port taken"), of: generation, outlivesItsServer: true))
        #expect(effects == [.apply] + Self.takingDown)
        _ = machine.handle(.tornDown)
        #expect(machine.state == .failed("port taken"))
        #expect(machine.handle(.startAsked(permitted: true)) == [.startServer(generation + 1)])
    }
}
