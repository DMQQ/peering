import Foundation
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

    @Test func aMacLinkAlwaysAsks() {
        #expect(decide(.openHost(hostID: "mac")) == .confirm)
        #expect(decide(.openHost(hostID: "mac"), session: true, shells: true) == .confirm)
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
        shells: Bool = false
    ) -> URLCommandPolicy.Decision {
        URLCommandPolicy.decide(command, isLocked: locked, hasLiveSession: session, hasLiveShells: shells)
    }
}
