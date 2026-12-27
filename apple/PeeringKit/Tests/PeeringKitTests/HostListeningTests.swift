import Testing

@testable import PeeringKit

struct HostListeningTests {
    private typealias Machine = HostListening<String>

    private static let takingDown = Machine.takingDown

    // MARK: - Start

    @Test func aStartFromIdleAsksForAServerAndShowsStarting() {
        var machine = Machine()
        let effects = machine.handle(.startAsked(permitted: true))
        #expect(effects == [.startServer(1)])
        #expect(machine.state == .starting(1))
        #expect(machine.shown == .starting)
        #expect(machine.currentGeneration == 1)
    }

    @Test func aStartWithoutThePermissionsStartsNothing() {
        var machine = Machine()
        #expect(machine.handle(.startAsked(permitted: false)).isEmpty)
        #expect(machine.state == .idle)
    }

    @Test func aStartWithoutThePermissionsTakesAnOldFailureOffTheWindow() {
        var (machine, generation) = Machine.starting()
        _ = machine.handle(.couldNotPrepare("no identity", of: generation))
        #expect(machine.shown == .failed("no identity"))
        #expect(machine.handle(.startAsked(permitted: false)).isEmpty)
        #expect(machine.shown == .idle)
    }

    @Test func aStartIsNotHeardWhileAServerIsUp() {
        var (starting, _) = Machine.starting()
        #expect(starting.handle(.startAsked(permitted: true)).isEmpty)
        #expect(starting.state == .starting(1))

        var (listening, _) = Machine.listening()
        #expect(listening.handle(.startAsked(permitted: true)).isEmpty)
        #expect(listening.handle(.startAsked(permitted: false)).isEmpty)
        #expect(listening.state == .listening(1, port: 7000))
    }

    @Test func aStartIsNotHeardWhileTheLastServerIsStillBeingTakenDown() {
        var (machine, _) = Machine.listening()
        _ = machine.handle(.stopAsked)
        #expect(machine.handle(.startAsked(permitted: true)).isEmpty)
        #expect(machine.state == .stopping(becauseOf: nil))
    }

    @Test func everyStartTakesAGenerationNoServerHadBefore() {
        var (machine, first) = Machine.listening()
        _ = machine.handle(.stopAsked)
        _ = machine.handle(.tornDown)
        #expect(machine.handle(.startAsked(permitted: true)) == [.startServer(first + 1)])
    }

    @Test func aServerThatCouldNotBePreparedShowsWhyTakesNothingDownAndLeavesStartWorking() {
        var (machine, generation) = Machine.starting()
        #expect(machine.handle(.couldNotPrepare("no identity", of: generation)).isEmpty)
        #expect(machine.state == .failed("no identity"))
        #expect(machine.shown == .failed("no identity"))
        #expect(machine.handle(.startAsked(permitted: true)) == [.startServer(generation + 1)])
    }

    @Test func aPreparationFailureOfAServerNoLongerStartingChangesNothing() {
        var (machine, generation) = Machine.listening()
        #expect(machine.handle(.couldNotPrepare("no identity", of: generation)).isEmpty)
        #expect(machine.handle(.couldNotPrepare("no identity", of: generation + 5)).isEmpty)
        #expect(machine.state == .listening(generation, port: 7000))
    }

    // MARK: - The listener

    @Test func aReadyListenerShowsItsPort() {
        var (machine, generation) = Machine.starting()
        let effects = machine.handle(.server(.listenerReady(port: 7001), of: generation, outlivesItsServer: false))
        #expect(effects == [.apply])
        #expect(machine.state == .listening(generation, port: 7001))
        #expect(machine.shown == .listening(port: 7001))
        #expect(machine.shown.isListening)
    }

    @Test func aProblemBeforeTheListenerIsReadyIsShownAndTheServerIsKept() {
        var (machine, generation) = Machine.starting()
        let effects = machine.handle(.server(.problem("no network"), of: generation, outlivesItsServer: false))
        #expect(effects == [.apply])
        #expect(machine.state == .waiting(generation, "no network"))
        #expect(machine.shown == .failed("no network"))
        #expect(machine.currentGeneration == generation)
        #expect(machine.handle(.startAsked(permitted: true)).isEmpty)
    }

    @Test func aListenerThatOpensAfterWaitingShowsItsPort() {
        var (machine, generation) = Machine.starting()
        _ = machine.handle(.server(.problem("no network"), of: generation, outlivesItsServer: false))
        _ = machine.handle(.server(.listenerReady(port: 7000), of: generation, outlivesItsServer: false))
        #expect(machine.shown == .listening(port: 7000))
    }

    @Test func aProblemWhileListeningIsAppliedButDoesNotBlankTheStatus() {
        var (machine, generation) = Machine.listening()
        #expect(machine.handle(.server(.problem("one bad client"), of: generation, outlivesItsServer: false)) == [.apply])
        #expect(machine.shown == .listening(port: 7000))
    }

    @Test func aListenerThatDiesIsTakenDownAndItsReasonStaysShown() {
        var (machine, generation) = Machine.listening(clients: ["phone"])
        let effects = machine.handle(.server(.listenerFailed("port lost"), of: generation, outlivesItsServer: true))
        #expect(effects == [.apply] + Self.takingDown)
        #expect(machine.state == .stopping(becauseOf: "port lost"))
        #expect(machine.shown == .failed("port lost"))
        #expect(machine.connectedClients.isEmpty)
        #expect(machine.handle(.tornDown).isEmpty)
        #expect(machine.state == .failed("port lost"))
    }

    // MARK: - Stop

    @Test func aStopUndoesTheSessionEffectsThenForgetsTheClientsThenStopsTheServer() {
        var (machine, _) = Machine.listening(clients: ["phone"])
        #expect(machine.handle(.stopAsked) == Self.takingDown)
        #expect(machine.state == .stopping(becauseOf: nil))
        #expect(machine.shown == .idle)
        #expect(machine.currentGeneration == nil)
        #expect(machine.handle(.tornDown).isEmpty)
        #expect(machine.state == .idle)
    }

    @Test func aStopBeforeTheListenerIsReadyTakesTheServerDown() {
        var (machine, _) = Machine.starting()
        #expect(machine.handle(.stopAsked) == Self.takingDown)
    }

    @Test func aStopWithNothingUpStillTakesDownAndClearsAFailure() {
        var idle = Machine()
        #expect(idle.handle(.stopAsked) == Self.takingDown)

        var (failed, generation) = Machine.starting()
        _ = failed.handle(.couldNotPrepare("no identity", of: generation))
        #expect(failed.handle(.stopAsked) == Self.takingDown)
        _ = failed.handle(.tornDown)
        #expect(failed.state == .idle)
    }

    @Test func aStopAskedWhileStoppingIsNotRunAgain() {
        var (machine, _) = Machine.listening()
        _ = machine.handle(.stopAsked)
        #expect(machine.handle(.stopAsked).isEmpty)
    }

    @Test func aStopAskedWhileAFailureIsBeingTakenDownKeepsTheReason() {
        var (machine, generation) = Machine.listening()
        _ = machine.handle(.server(.listenerFailed("port lost"), of: generation, outlivesItsServer: true))
        #expect(machine.handle(.stopAsked).isEmpty)
        _ = machine.handle(.tornDown)
        #expect(machine.state == .failed("port lost"))
    }

    @Test func tornDownOutsideAStopChangesNothing() {
        var (machine, generation) = Machine.listening()
        #expect(machine.handle(.tornDown).isEmpty)
        #expect(machine.state == .listening(generation, port: 7000))
    }

    // MARK: - Clients

    @Test func aClientLeavingWhileAnotherStaysUndoesNothing() {
        var (machine, generation) = Machine.listening(clients: ["phone", "tablet"])
        #expect(machine.handle(.server(.clientDisconnected("phone"), of: generation, outlivesItsServer: false)) == [.apply])
        #expect(machine.connectedClients == ["tablet"])
    }

    @Test func theLastClientLeavingRunsLastClientLeftAfterItsOwnDisconnectIsApplied() {
        var (machine, generation) = Machine.listening(clients: ["phone", "tablet"])
        _ = machine.handle(.server(.clientDisconnected("phone"), of: generation, outlivesItsServer: false))
        let effects = machine.handle(.server(.clientDisconnected("tablet"), of: generation, outlivesItsServer: false))
        #expect(effects == [.apply, .lastClientLeft])
        #expect(machine.connectedClients.isEmpty)
        #expect(machine.state == .listening(generation, port: 7000))
    }

    @Test func aClientConnectingTwiceIsOneClient() {
        var (machine, generation) = Machine.listening(clients: ["phone", "phone"])
        #expect(machine.connectedClients == ["phone"])
        #expect(machine.handle(.server(.clientDisconnected("phone"), of: generation, outlivesItsServer: false)) == [.apply, .lastClientLeft])
    }

    @Test func aClientCanConnectBeforeTheListenerIsReady() {
        var (machine, generation) = Machine.starting()
        #expect(machine.handle(.server(.clientConnected("relayed"), of: generation, outlivesItsServer: false)) == [.apply])
        #expect(machine.connectedClients == ["relayed"])
    }

    @Test func aDisconnectThatLeavesNobodyRunsLastClientLeftEvenForAClientNotOnTheList() {
        var (machine, generation) = Machine.listening()
        let effects = machine.handle(.server(.clientDisconnected("never seen"), of: generation, outlivesItsServer: false))
        #expect(effects == [.apply, .lastClientLeft])
    }
}

extension HostListening where Reason == String {
    static var takingDown: [Effect] { [.endSessionEffects, .forgetClients, .stopServer] }

    /// A server asked for and not yet ready, with its generation.
    static func starting() -> (machine: Self, generation: Generation) {
        var machine = Self()
        guard case .startServer(let generation)? = machine.handle(.startAsked(permitted: true)).first else {
            Issue.record("a start from idle did not ask for a server")
            return (machine, 0)
        }
        return (machine, generation)
    }

    /// Listening on port 7000 with these clients connected.
    static func listening(clients: [String] = []) -> (machine: Self, generation: Generation) {
        var (machine, generation) = starting()
        _ = machine.handle(.server(.listenerReady(port: 7000), of: generation, outlivesItsServer: false))
        for client in clients {
            _ = machine.handle(.server(.clientConnected(client), of: generation, outlivesItsServer: false))
        }
        return (machine, generation)
    }
}
