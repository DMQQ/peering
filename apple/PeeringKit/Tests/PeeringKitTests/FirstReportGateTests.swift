import Testing

@testable import PeeringKit

@MainActor
@Suite("Waiting for the first network report")
struct FirstReportGateTests {
    @Test("what is asked before the report runs when it arrives, once and in order")
    func holdsUntilReported() {
        let gate = FirstReportGate()
        var ran: [Int] = []
        gate.whenReported { ran.append(1) }
        gate.whenReported { ran.append(2) }
        #expect(ran.isEmpty)

        gate.reported()
        gate.reported()

        #expect(ran == [1, 2])
    }

    @Test("what is asked after the report runs at once")
    func runsAtOnce() {
        let gate = FirstReportGate()
        gate.reported()
        var ran = false
        gate.whenReported { ran = true }
        #expect(ran)
    }
}
