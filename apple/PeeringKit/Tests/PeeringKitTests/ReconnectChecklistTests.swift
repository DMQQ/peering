import Testing
@testable import PeeringKit

struct ReconnectChecklistTests {
    @Test("a redial starts at reaching the Mac, after the lost link")
    func redial() {
        let list = ReconnectChecklist(stage: .redialling(attempt: 2, overRelay: false))
        #expect(list.rows.map(\.step) == [.linkLost, .reachMac(overRelay: false), .secure, .resumePicture])
        #expect(list.rows.map(\.state) == [.done, .current, .pending, .pending])
    }

    @Test("a move onto the relay is followed by reaching the Mac over it")
    func moveToRelay() {
        let list = ReconnectChecklist(stage: .movingToRelay)
        #expect(list.rows.map(\.step) == [.linkLost, .moveToRelay, .reachMac(overRelay: true), .secure, .resumePicture])
        #expect(list.rows.filter { $0.state == .current }.count == 1)
    }

    @Test("waiting for the Mac has exactly one step under way")
    func waiting() {
        let list = ReconnectChecklist(stage: .waitingForMac)
        #expect(list.rows[1] == .init(step: .waitForMac, state: .current))
        #expect(list.rows.first?.state == .done)
    }

    @Test("a redial moves on to securing at the handshake and to the picture once ready")
    func progress() {
        let handshake = ReconnectChecklist(stage: .redialling(attempt: 1, overRelay: nil), reached: .handshake)
        #expect(handshake.rows.map(\.state) == [.done, .done, .current, .pending])
        let ready = ReconnectChecklist(stage: .redialling(attempt: 1, overRelay: nil), reached: .ready)
        #expect(ready.rows.map(\.state) == [.done, .done, .done, .current])
    }

    @Test("a recovered link has every step done")
    func recovered() {
        let list = ReconnectChecklist(stage: .waitingForMac, reached: .recovered)
        #expect(list.rows.allSatisfy { $0.state == .done })
    }
}
