import Testing

@testable import PeeringKit

@Suite("Whether the Mac can send a file")
struct FileSendAvailabilityTests {
    @Test("with no phone connected there is nobody to send to")
    func noPhone() {
        let availability = FileSendAvailability(phone: nil)
        #expect(availability == .noPhone)
        #expect(availability.canSend == false)
    }

    @Test("a phone from before file offers needs updating, and is named")
    func olderPhone() {
        let availability = FileSendAvailability(phone: .init(name: "Ana's iPhone", acceptsFileOffers: false))
        #expect(availability == .phoneNeedsUpdate(phoneName: "Ana's iPhone"))
        #expect(availability.canSend == false)
    }

    @Test("a phone that accepts offers can be sent to")
    func readyPhone() {
        let availability = FileSendAvailability(phone: .init(name: "Ana's iPhone", acceptsFileOffers: true))
        #expect(availability == .ready(phoneName: "Ana's iPhone"))
        #expect(availability.canSend)
    }
}
