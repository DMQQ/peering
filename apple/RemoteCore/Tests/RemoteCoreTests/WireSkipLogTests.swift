import Testing

@testable import RemoteCore

@Suite("The line written for something a newer peer sent")
struct WireSkipLogTests {
    @Test func isWrittenOnceForEachKindHoweverOftenItArrives() {
        var log = WireSkipLog()

        #expect(log.firstSightings(in: [.frameKind(0x7E), .frameKind(0x7E), .frameKind(0x7F)]) == [.frameKind(0x7E), .frameKind(0x7F)])
        #expect(log.firstSightings(in: [.frameKind(0x7F), .frameKind(0x7E)]).isEmpty)
        #expect(log.firstSightings(in: [.frameKind(0x70)]) == [.frameKind(0x70)])
    }

    @Test func isWrittenAgainOnTheNextSession() {
        var first = WireSkipLog()
        var second = WireSkipLog()

        #expect(first.firstSightings(in: [.frameKind(0x7E)]) == [.frameKind(0x7E)])
        #expect(second.firstSightings(in: [.frameKind(0x7E)]) == [.frameKind(0x7E)])
    }

    @Test func stopsBeingWrittenForAPeerThatKeepsInventingKinds() {
        var log = WireSkipLog()
        let written = log.firstSightings(in: (0..<200).map { WireSkip.frameKind(UInt8($0)) })

        #expect(written.count == 64)
        #expect(log.firstSightings(in: [.frameKind(250)]).isEmpty)
    }

    @Test func carriesAPeersValueCutShort() {
        let unknown = UnknownWireValue(type: MouseButton.self, value: String(repeating: "x", count: 500))
        #expect(unknown.value.count == 64)
    }
}
