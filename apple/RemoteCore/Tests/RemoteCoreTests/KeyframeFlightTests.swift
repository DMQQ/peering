import Testing

@testable import RemoteCore

@Suite("One keyframe on the wire at a time")
struct KeyframeFlightTests {
    @Test("with nothing going out, a keyframe is asked for at once")
    func asksWhenIdle() {
        var flight = KeyframeFlight()
        let asks = flight.shouldAsk()
        #expect(asks)
    }

    @Test("asks while a keyframe goes out are held, and made once when it has left")
    func holdsAsksDuringFlight() {
        var flight = KeyframeFlight()
        flight.sendStarted(isKeyframe: true)
        let first = flight.shouldAsk()
        let second = flight.shouldAsk()
        let due = flight.sendFinished(isKeyframe: true)
        let dueAgain = flight.sendFinished(isKeyframe: true)
        #expect(!first)
        #expect(!second)
        #expect(due)
        #expect(!dueAgain)
    }

    @Test("a delta going out holds nothing back")
    func deltasDoNotHold() {
        var flight = KeyframeFlight()
        flight.sendStarted(isKeyframe: false)
        let asks = flight.shouldAsk()
        #expect(asks)
    }

    @Test("a keyframe that leaves with nothing asked meanwhile asks for nothing")
    func nothingOwed() {
        var flight = KeyframeFlight()
        flight.sendStarted(isKeyframe: true)
        let due = flight.sendFinished(isKeyframe: true)
        #expect(!due)
    }
}
