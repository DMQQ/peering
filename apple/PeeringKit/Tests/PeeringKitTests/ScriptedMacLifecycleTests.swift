import Foundation
import RemoteCore
import RemoteCoreTestSupport
import Testing

@testable import PeeringKit

extension ScriptedMacSessionTests {
    @Suite("A lifecycle moved by a real wire")
    struct Lifecycle {
        @Test("a session the Mac drops while the app is away is returning from the drop until the dial made on the return is ready")
        func aDropWhileAwayIsPutBackOnTheReturn() async throws {
            try await ScriptedMacBench.run { bench in
                let phone = PhoneLifecycle()
                let opening = try #require(phone.dial(askedBy: .opened(takingOver: false)))
                let opened = phone.makeWire(for: opening, on: bench)
                defer { opened.disconnect() }
                let (link, _) = try await bench.bringUp(opened)
                try #require(await waitUntil(within: 5) { phone.read { $0.state == .ready(opening) } })
                #expect(!phone.read(\.isReturningFromBackground))

                phone.send(.appEnteredBackground)
                link.hangUp()
                try #require(await waitUntil(within: 10) { phone.read(\.isReconnecting) }, "the drop never reached the lifecycle")
                #expect(phone.read(\.isReturningFromBackground))
                #expect(phone.send(.redialTimerFired(pictureInPictureIsActive: false)).isEmpty)

                let returning = try #require(phone.dial(askedBy: .appReturned(canDialNow: true)))
                #expect(returning == SessionLifecycle.Dial(intent: .returnFromBackground, number: 2))
                #expect(phone.read(\.isReturningFromBackground))
                let returned = phone.makeWire(for: returning, on: bench)
                defer { returned.disconnect() }
                _ = try await bench.bringUp(returned)
                try #require(await waitUntil(within: 5) { phone.read { $0.state == .ready(returning) } })
                #expect(!phone.read(\.isReturningFromBackground))
                #expect(phone.read(\.isComingBack))
            }
        }

        @Test("a session the Mac drops in front of the person is redialled as a plain resume, never as a return")
        func aDropInUseIsAResume() async throws {
            try await ScriptedMacBench.run { bench in
                let phone = PhoneLifecycle()
                let opening = try #require(phone.dial(askedBy: .opened(takingOver: false)))
                let opened = phone.makeWire(for: opening, on: bench)
                defer { opened.disconnect() }
                let (link, _) = try await bench.bringUp(opened)
                try #require(await waitUntil(within: 5) { phone.read { $0.state == .ready(opening) } })

                link.hangUp()
                try #require(await waitUntil(within: 10) { phone.read(\.isReconnecting) }, "the drop never reached the lifecycle")
                #expect(!phone.read(\.isReturningFromBackground))

                let resuming = try #require(phone.dial(askedBy: .redialTimerFired(pictureInPictureIsActive: false)))
                #expect(resuming.intent == .resume)
                let resumed = phone.makeWire(for: resuming, on: bench)
                defer { resumed.disconnect() }
                _ = try await bench.bringUp(resumed)
                try #require(await waitUntil(within: 5) { phone.read { $0.state == .ready(resuming) } })
                #expect(!phone.read(\.isReturningFromBackground))
            }
        }
    }
}
