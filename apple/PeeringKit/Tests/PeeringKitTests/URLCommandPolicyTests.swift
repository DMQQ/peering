import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

@Suite("What a peering link may do")
struct URLCommandPolicyTests {
    private func parse(_ text: String) -> URLCommand? {
        URL(string: text).flatMap(URLCommandPolicy.parse)
    }

    @Test func readsTheLinksTheWidgetsSend() {
        #expect(parse("peering://connect") == .connect(hostID: nil))
        #expect(parse("peering://connect?id=abc") == .connect(hostID: "abc"))
        #expect(parse("peering://disconnect") == .disconnect)
        #expect(parse("peering://end-shells") == .endShells)
    }

    @Test func theShareExtensionsHandoverIsReadAndNeverAsksFirst() {
        #expect(parse("peering://send") == .receiveShared)
        #expect(URLCommandPolicy.decide(.receiveShared, isLocked: false, hasLiveSession: true, hasLiveShells: true) == .run)
        #expect(URLCommandPolicy.decide(.receiveShared, isLocked: true, hasLiveSession: false, hasLiveShells: false) == .holdUntilUnlock)
    }

    /// What the system camera opens after reading the code on the Mac's screen. The link is kept whole: the secret in it proves the scan.
    @Test func aScannedPairingCodeOpensPairingWithTheWholeLink() throws {
        let text = "peering://pair?code=123456&secret=5e5e"
        let url = try #require(URL(string: text))
        #expect(parse(text) == .pairingCode(url))
        #expect(parse(PairingPayload.encode(code: "123456", secret: Data([0x5E, 0x5E]))) == .pairingCode(url))
        #expect(decide(.pairingCode(url), session: true, shells: true) == .run)
    }

    @Test func aChatLinkNeedsAChatID() {
        let chat = UUID()
        #expect(parse("peering://chat?id=\(chat.uuidString)&host=h") == .chat(chatID: chat, hostID: "h"))
        #expect(parse("peering://chat") == nil)
        #expect(parse("peering://chat?id=nope") == nil)
    }

    @Test func anUnlockLinkNeedsAHost() {
        #expect(parse("peering://unlock?host=abc") == .unlock(hostID: "abc"))
        #expect(parse("peering://unlock") == nil)
        #expect(parse("peering://unlock?host=") == nil)
    }

    @Test func anUnlockLinkAsksOnlyWhenASessionIsLive() {
        let command = URLCommand.unlock(hostID: "abc")
        #expect(URLCommandPolicy.decide(command, isLocked: false, hasLiveSession: false, hasLiveShells: false) == .run)
        #expect(URLCommandPolicy.decide(command, isLocked: false, hasLiveSession: true, hasLiveShells: false) == .confirm)
        #expect(URLCommandPolicy.decide(command, isLocked: true, hasLiveSession: false, hasLiveShells: false) == .holdUntilUnlock)
    }

    @Test func aWakeLinkNeedsAHost() {
        #expect(parse("peering://wake?host=abc") == .wake(hostID: "abc"))
        #expect(parse("peering://wake") == nil)
        #expect(parse("peering://wake?host=") == nil)
    }

    @Test func aWakeLinkAsksOnlyWhenASessionIsLive() {
        let command = URLCommand.wake(hostID: "abc")
        #expect(URLCommandPolicy.decide(command, isLocked: false, hasLiveSession: false, hasLiveShells: false) == .run)
        #expect(URLCommandPolicy.decide(command, isLocked: false, hasLiveSession: true, hasLiveShells: false) == .confirm)
        #expect(URLCommandPolicy.decide(command, isLocked: true, hasLiveSession: false, hasLiveShells: false) == .holdUntilUnlock)
    }

    @Test func ignoresOtherSchemesAndHosts() {
        #expect(parse("https://example.com/disconnect") == nil)
        #expect(parse("peering://format-disk") == nil)
    }

    @Test func endingALiveSessionAsksFirst() {
        #expect(decide(.disconnect, session: true) == .confirm)
        #expect(decide(.endShells, shells: true) == .confirm)
    }

    @Test func endingNothingJustRuns() {
        #expect(decide(.disconnect) == .run)
        #expect(decide(.endShells) == .run)
    }

    @Test func connectingWithNothingLiveJustRuns() {
        #expect(decide(.connect(hostID: nil), shells: true) == .run)
    }

    @Test func connectingOverALiveSessionAsksFirst() {
        #expect(decide(.connect(hostID: "mac"), session: true) == .confirm)
    }

    @Test func aMacLinkWithNothingLiveJustRuns() {
        #expect(decide(.openHost(hostID: "mac")) == .run)
        #expect(decide(.openHost(hostID: "mac"), shells: true) == .run)
    }

    @Test func aMacLinkOverAnotherLiveMacAsksFirst() {
        #expect(decide(.openHost(hostID: "mac"), session: true) == .confirm)
    }

    @Test func aLinkToTheMacAlreadyOpenJustRuns() {
        for command in [URLCommand.connect(hostID: "mac"), .openHost(hostID: "mac"), .wake(hostID: "mac")] {
            #expect(decide(command, session: true, targetIsOpen: true) == .run)
        }
    }

    @Test func aCommandNamesItsMac() {
        #expect(URLCommand.openHost(hostID: "mac").hostID == "mac")
        #expect(URLCommand.connect(hostID: nil).hostID == nil)
        #expect(URLCommand.disconnect.hostID == nil)
    }

    @Test func everythingWaitsBehindTheLock() {
        for command in [URLCommand.connect(hostID: nil), .openHost(hostID: "mac"), .chat(chatID: UUID(), hostID: nil), .pairingCode(URL(string: "peering://pair?code=123456")!), .disconnect, .endShells] {
            #expect(decide(command, locked: true, session: true, shells: true) == .holdUntilUnlock)
        }
    }

    private func decide(
        _ command: URLCommand,
        locked: Bool = false,
        session: Bool = false,
        shells: Bool = false,
        targetIsOpen: Bool = false
    ) -> URLCommandPolicy.Decision {
        URLCommandPolicy.decide(command, isLocked: locked, hasLiveSession: session, hasLiveShells: shells, targetIsOpen: targetIsOpen)
    }
}
