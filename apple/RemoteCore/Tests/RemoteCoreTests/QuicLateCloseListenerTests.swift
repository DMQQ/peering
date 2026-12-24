import Foundation
import Testing
import os

@testable import RemoteCore

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("A link that closed before anyone listened for it")
    struct QuicLateCloseListenerTests {
        @Test("says so to whoever listens afterwards, and hands over none of its frames")
        func lateCloseHandlerStillHearsTheEnd() async throws {
            try await withTestEnds { client, mac in
                let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: mac), label: "test.listener")
                defer { listener.cancel() }
                let accepted = OSAllocatedUnfairLock<QuicFrameLink?>(initialState: nil)
                listener.onLink = { link, _ in accepted.withLock { $0 = link } }

                let phone = try QuicFrameLink.dial(try #require(QuicAddress(host: "127.0.0.1", port: listener.localPort)), relay: nil, configuration: QuicConfiguration(identity: client), label: "test.phone")
                let sent = Counter()
                phone.send(bytes: FrameEncoder.encode(Frame(kind: .command, payload: Data("hello".utf8)))) { _ in sent.add() }
                #expect(await loopbackEventually { sent.value == 1 })
                phone.close()
                #expect(await loopbackEventually { listener.queue.sync { listener.entries.isEmpty } })
                let link = try #require(accepted.withLock { $0 })

                let frames = Counter()
                let closes = Counter()
                link.onFrame = { _ in frames.add() }
                link.onClose = { _ in closes.add() }

                #expect(await loopbackEventually { closes.value == 1 })
                #expect(frames.value == 0)
            }
        }

        @Test("a listener cancelled by a process about to exit has told its phones by the time it returns")
        func cancelAndWaitTellsThePhone() async throws {
            try await withTestEnds { client, mac in
                let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: mac), label: "test.listener")
                let accepted = OSAllocatedUnfairLock<QuicFrameLink?>(initialState: nil)
                listener.onLink = { link, _ in accepted.withLock { $0 = link } }
                let phone = try QuicFrameLink.dial(try #require(QuicAddress(host: "127.0.0.1", port: listener.localPort)), relay: nil, configuration: QuicConfiguration(identity: client), label: "test.phone")
                defer { phone.close() }
                let reason = OSAllocatedUnfairLock<String?>(initialState: nil)
                phone.onClose = { told in reason.withLock { $0 = told ?? "" } }
                #expect(await loopbackEventually { accepted.withLock { $0 != nil } })

                listener.cancelAndWait()

                #expect(listener.queue.sync { listener.entries.isEmpty })
                #expect(await loopbackEventually { reason.withLock { $0?.contains("listener stopped") == true } })
            }
        }
    }
}
