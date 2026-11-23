import Testing
@testable import RemoteCore

struct GoodbyeFrameTests {
    @Test func goodbyeTravelsOnTheInteractiveStream() {
        #expect(StreamRouting.stream(for: Frame(kind: .goodbye)) == .interactive)
    }

    @Test func goodbyeSurvivesFraming() throws {
        var decoder = FrameDecoder()
        decoder.append(FrameEncoder.encode(Frame(kind: .goodbye)))
        #expect(try decoder.next()?.kind == .goodbye)
    }
}
