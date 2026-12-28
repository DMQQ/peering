import RemoteCore
import Testing

@testable import PeeringKit

@Suite("The Mac sends a phone only what its hello said it understands")
struct ClientCapabilitiesTests {
    private func hello(
        supportsDirectCandidates: Bool? = nil,
        supportsStreams: Bool? = nil,
        supportsFrontmostApp: Bool? = nil,
        readsAgentThinking: Bool? = nil,
        readsWallpaper: Bool? = nil,
        acceptsFileOffers: Bool? = nil,
        readsHostSettings: Bool? = nil,
        skipsUnknownMessages: Bool? = nil,
        videoCodecs: [String]? = nil
    ) -> ClientHello {
        ClientHello(
            clientID: "phone", clientName: "Phone", protocolVersion: ProtocolInfo.version, wantsPairing: false,
            videoCodecs: videoCodecs,
            supportsDirectCandidates: supportsDirectCandidates,
            supportsStreams: supportsStreams,
            supportsFrontmostApp: supportsFrontmostApp,
            readsAgentThinking: readsAgentThinking,
            readsWallpaper: readsWallpaper,
            acceptsFileOffers: acceptsFileOffers,
            readsHostSettings: readsHostSettings,
            skipsUnknownMessages: skipsUnknownMessages
        )
    }

    /// The build that shipped before each field says nothing about it, and would end the session on the message.
    @Test func aHelloThatSaysNothingIsSentNothingOptional() {
        #expect(ClientCapabilities(hello()) == ClientCapabilities())
    }

    @Test func aPhoneThatSaysNoIsReadAsNo() {
        let capabilities = ClientCapabilities(hello(
            supportsDirectCandidates: false, supportsStreams: false, supportsFrontmostApp: false, readsAgentThinking: false,
            readsWallpaper: false, acceptsFileOffers: false, readsHostSettings: false, skipsUnknownMessages: false
        ))

        #expect(capabilities == ClientCapabilities())
    }

    @Test func eachThingAPhoneSaysItTakesIsItsOwnAnswer() {
        #expect(ClientCapabilities(hello(supportsDirectCandidates: true)).supportsDirectCandidates)
        #expect(ClientCapabilities(hello(supportsStreams: true)).supportsStreams)
        #expect(ClientCapabilities(hello(supportsFrontmostApp: true)).supportsFrontmostApp)
        #expect(ClientCapabilities(hello(readsAgentThinking: true)).readsAgentThinking)
        #expect(ClientCapabilities(hello(readsWallpaper: true)).readsWallpaper)
        #expect(ClientCapabilities(hello(acceptsFileOffers: true)).acceptsFileOffers)
        #expect(ClientCapabilities(hello(readsHostSettings: true)).readsHostSettings)
        #expect(ClientCapabilities(hello(skipsUnknownMessages: true)).skipsUnknownMessages)
    }

    /// A wallpaper sent to a phone that only said it takes file offers ends that phone's session.
    @Test func oneAnswerDoesNotGrantAnother() {
        var onlyFileOffers = ClientCapabilities()
        onlyFileOffers.acceptsFileOffers = true

        #expect(ClientCapabilities(hello(acceptsFileOffers: true)) == onlyFileOffers)
    }

    @Test func theCodecsItDecodesAreKeptAsSaidAndNilWhenUnsaid() {
        #expect(ClientCapabilities(hello(videoCodecs: ["hevc", "h264"])).videoCodecs == ["hevc", "h264"])
        #expect(ClientCapabilities(hello()).videoCodecs == nil)
    }
}
