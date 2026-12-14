import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

@Suite("Which phones the Mac still pushes a Live Activity to")
struct HostLiveActivityPublisherReachTests {
    /// What the test controls from outside the publisher's queue.
    private final class World: @unchecked Sendable {
        private let lock = NSLock()
        private var sentEvents: [RelayActivityEvent] = []  // guarded by lock
        private var presence = PhonePresence.background  // guarded by lock
        private var now = Date(timeIntervalSince1970: 1_000_000)  // guarded by lock

        let asked: AsyncStream<String>
        private let askedContinuation: AsyncStream<String>.Continuation

        init() {
            (asked, askedContinuation) = AsyncStream.makeStream(of: String.self)
        }

        var ends: Int { lock.withLock { sentEvents.filter { $0 == .end }.count } }
        func presence(of clientID: String) -> PhonePresence {
            askedContinuation.yield(clientID)
            return lock.withLock { presence }
        }
        var currentTime: Date { lock.withLock { now } }

        func record(_ event: RelayActivityEvent) { lock.withLock { sentEvents.append(event) } }
        func phoneLeft() { lock.withLock { presence = .gone } }
        func advance(hours: Double) { lock.withLock { now += hours * 3600 } }
    }

    private func publisher(_ world: World) -> HostLiveActivityPublisher {
        HostLiveActivityPublisher(
            hostID: "host",
            flushTimeout: 120,
            presence: { world.presence(of: $0) },
            observedChats: { _ in [] },
            clock: { world.currentTime },
            send: { push, done in
                world.record(push.event)
                done()
            }
        )
    }

    private func showCard(on publisher: HostLiveActivityPublisher, client: String) {
        publisher.sessionBegan(clientID: client, viaRelay: false)
        publisher.tokens(
            clientID: client,
            ActivityTokenPayload(activity: .session, pushToken: "token-\(client)", pushToStartToken: "start-\(client)", environment: .production)
        )
    }

    /// The publisher works on its own serial queue, so a question about a made-up phone is answered only after everything asked before it.
    private func everythingSoFarHasRun(_ publisher: HostLiveActivityPublisher, _ world: World) async {
        let marker = UUID().uuidString
        publisher.changed(clientID: marker)
        for await clientID in world.asked where clientID == marker { break }
    }

    /// The Mac stopping ends every card it still holds, so the ends it sends count the phones it kept.
    private func endsSentWhenTheMacStops(_ publisher: HostLiveActivityPublisher, _ world: World) async -> Int {
        await withCheckedContinuation { continuation in
            publisher.hostStopping { continuation.resume() }
        }
        return world.ends
    }

    @Test func aPhoneThatAskedToBeForgottenIsPushedNothingMore() async {
        let world = World()
        let publisher = publisher(world)
        showCard(on: publisher, client: "kept")
        showCard(on: publisher, client: "forgotten")

        publisher.forget(clientID: "forgotten")

        #expect(await endsSentWhenTheMacStops(publisher, world) == 1)
    }

    @Test func aPhoneGoneForAnHourStillHasItsCard() async {
        let world = World()
        let publisher = publisher(world)
        showCard(on: publisher, client: "phone")
        publisher.sessionEnded(clientID: "phone", byHost: false)
        world.phoneLeft()
        await everythingSoFarHasRun(publisher, world)

        world.advance(hours: 1)
        publisher.changed(clientID: "phone")

        #expect(await endsSentWhenTheMacStops(publisher, world) == 1)
    }

    @Test func aPhoneGoneForMoreThanADayIsDropped() async {
        let world = World()
        let publisher = publisher(world)
        showCard(on: publisher, client: "phone")
        publisher.sessionEnded(clientID: "phone", byHost: false)
        world.phoneLeft()
        await everythingSoFarHasRun(publisher, world)

        world.advance(hours: 25)
        publisher.changed(clientID: "phone")

        #expect(await endsSentWhenTheMacStops(publisher, world) == 0)
    }

    @Test func aChatChangingForAPhoneNeverSeenKeepsNothing() async {
        let world = World()
        world.phoneLeft()
        let publisher = publisher(world)

        publisher.changed(clientID: "stranger")

        #expect(await endsSentWhenTheMacStops(publisher, world) == 0)
    }
}
