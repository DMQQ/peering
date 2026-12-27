import Darwin
import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests.Reconnect {
    @Test func aReadySessionKeepsWorkingWhileAStrangerSendsJunkToTheMacsPort() async throws {
        try await withPairedMac { mac, session, log, _ in
            let (control, _) = try await bringUp(mac, session, log)
            let macSide = AnsweringMac(control, answersPings: true)

            let socket = Darwin.socket(AF_INET, SOCK_DGRAM, 0)
            try #require(socket >= 0, "no UDP socket for the stranger")
            defer { close(socket) }
            var target = sockaddr_in()
            target.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            target.sin_family = sa_family_t(AF_INET)
            target.sin_port = mac.port.bigEndian
            target.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))
            func send(_ bytes: [UInt8]) {
                _ = withUnsafePointer(to: &target) {
                    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                        sendto(socket, bytes, bytes.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                    }
                }
            }
            for index in 0..<200 {
                send([])
                send([0])
                send([0x40] + (0..<16).map { _ in UInt8.random(in: 0...255) } + [UInt8](repeating: UInt8(index & 0xFF), count: 40))
            }

            let pingsBefore = macSide.frames(.ping).count
            let replyBefore = session.lock.withLock { session.liveness.lastReplyAt }
            session.sendPing()
            let answered = await waitUntil(within: 5) { (session.lock.withLock { session.liveness.lastReplyAt } ?? 0) > (replyBefore ?? 0) }
            #expect(answered, "a ping after the junk was not answered")
            #expect(macSide.frames(.ping).count > pingsBefore)
            #expect(session.phase == .ready, "\(log.phases)")
            #expect(log.failure == nil)
            #expect(await mac.nextConnection(within: 1) == nil, "the junk opened a connection on the Mac")
        }
    }
}
