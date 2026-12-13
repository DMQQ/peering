import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests {
    /// End to end: a route decided from addresses is dialled at a real scripted Mac and must reach ready.
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("Dialling the route a decision picks")
    struct ClientRouteDialTests {
        private static let hostID = "route-mac"
        /// Short so a failing case ends quickly; the real values are the app's.
        private static let timeouts = RouteDecision.Timeouts(current: 10, possiblyStale: 2)

        private func addresses(_ build: (inout RouteAddresses) -> Void) -> RouteAddresses {
            var addresses = RouteAddresses(hostID: Self.hostID, name: "Route Mac", phoneOnLocalNetwork: false)
            build(&addresses)
            return addresses
        }

        /// Decides `intent`, dials what it picked at the scripted Mac, and returns whether the session reached ready.
        private func dialAndGreet(_ intent: RouteIntent, _ routes: (UInt16) -> RouteAddresses) async throws -> (RoutePlan, Bool) {
            let pins = TestPins()
            defer { pins.destroy() }
            var outcome: (RoutePlan, Bool) = (.unavailable, false)
            try await withTestEnds { client, macIdentity in
                #expect(pins.store.record(hostID: Self.hostID, publicKey: macIdentity.publicKeyBytes))
                let mac = try ScriptedMac(identity: macIdentity)
                await mac.start()
                defer { mac.stop() }
                let log = SessionLog()
                let session = ClientSession(identity: client, clientID: "phone-1", clientName: "Test iPhone", pins: pins.store, onEvent: { log.record($0) })
                defer { session.disconnect() }

                let decision = routes(mac.port).decide(intent, timeouts: Self.timeouts)
                let dial = try #require(decision.dial, "\(intent) planned \(decision.plan) with nothing to dial")
                let attempt = Task { await session.connect(to: dial.target, timeout: dial.timeout) }
                let link = try #require(await mac.nextConnection(), "the client never reached the Mac on \(decision.plan): \(String(describing: log.failure))")
                _ = try await greet(link, serverID: Self.hostID, alreadyPaired: true)
                await attempt.value
                outcome = (decision.plan, await log.wait { $0.isReady })
            }
            return outcome
        }

        @Test("relaunched on the hotspot with Tailscale on file: the hotspot address is dialled and the session is ready")
        func relaunchOnHotspot() async throws {
            let (plan, ready) = try await dialAndGreet(.automatic) { port in
                addresses {
                    $0.hotspotAddress = "127.0.0.1:\(port)"
                    $0.tailnetAddress = RouteSamples.tailnetAddress
                }
            }
            #expect(plan == .lan(.hotspot, racingRelay: false))
            #expect(ready)
        }

        @Test("the menu's Tailscale choice dials the Tailscale address and the session is ready")
        func explicitTailnet() async throws {
            let (plan, ready) = try await dialAndGreet(.tailnet) { port in
                addresses { $0.tailnetAddress = "127.0.0.1:\(port)" }
            }
            #expect(plan == .tailnet(racingRelay: false))
            #expect(ready)
        }

        @Test("on Wi-Fi with the Mac listed on Bonjour, the listing is dialled and the session is ready")
        func bonjourOnWiFi() async throws {
            let (plan, ready) = try await dialAndGreet(.automatic) { port in
                RouteAddresses(
                    hostID: Self.hostID, name: "Route Mac", phoneOnLocalNetwork: true,
                    bonjourHost: RouteSamples.lanHost("127.0.0.1", port: port, id: Self.hostID),
                    hotspotAddress: RouteSamples.hotspotAddress
                )
            }
            #expect(plan == .lan(.bonjour, racingRelay: false))
            #expect(ready)
        }

        @Test("the menu's LAN choice on the hotspot dials the hotspot address and the session is ready")
        func explicitLANOnHotspot() async throws {
            let (plan, ready) = try await dialAndGreet(.lan) { port in
                addresses { $0.hotspotAddress = "127.0.0.1:\(port)" }
            }
            #expect(plan == .lan(.hotspot, racingRelay: false))
            #expect(ready)
        }
    }
}
