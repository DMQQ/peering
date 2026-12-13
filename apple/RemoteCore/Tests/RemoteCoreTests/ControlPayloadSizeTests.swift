import Foundation
import Testing

@testable import RemoteCore

@Suite("How large a control message may be")
struct ControlPayloadSizeTests {
    @Test("a payload at the limit fits and one byte more does not")
    func limitIsInclusive() {
        let limit = ProtocolInfo.maxControlPayload
        #expect(ControlPayloadSize.fits(Data(count: limit)))
        #expect(ControlPayloadSize.fits(Data(count: limit + 1)) == false)
    }

    @Test("a smaller limit is honoured")
    func customLimit() {
        #expect(ControlPayloadSize.fits(Data(count: 10), limit: 10))
        #expect(ControlPayloadSize.fits(Data(count: 11), limit: 10) == false)
    }

    @Test("an identifier is measured in UTF-8 bytes, not characters")
    func identifierCountsBytes() {
        let ascii = String(repeating: "a", count: ControlPayloadSize.identifierLimit)
        // "é" is two bytes, so half as many characters reach the same limit.
        let accented = String(repeating: "é", count: ControlPayloadSize.identifierLimit / 2 + 1)
        #expect(ControlPayloadSize.fitsIdentifier(ascii))
        #expect(ControlPayloadSize.fitsIdentifier(ascii + "a") == false)
        #expect(ControlPayloadSize.fitsIdentifier(accented) == false)
    }

    @Test("an empty identifier fits")
    func emptyIdentifier() {
        #expect(ControlPayloadSize.fitsIdentifier(""))
    }
}
