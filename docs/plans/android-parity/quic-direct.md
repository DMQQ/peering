# W13: direct path over QUIC on Android

## What iOS does
Paths relative to `apple/RemoteCore/Sources/RemoteCore`.

- Only the phone probes and moves; the Mac knocks and follows (`Quic/QuicDirectPathPolicy.swift:3-9`).
- A mover starts for every relayed QUIC session (`ClientSession+QuicDirectPath.swift:14-44`).
- Each tick: ask the relay where the Mac is, knock there, send a 12 byte echo to every candidate, and hand
  only an address that answered to quiche (`QuicDirectPathPolicy.swift:122-166`, `Quic/DirectProbe.swift`).
  Schedule 12 x 250 ms then every 2 s (`DirectPathSchedule.swift`), verdict at 8 s.
- A validated path that beats the current one is migrated onto. Rank lan, ipv6, forward or punched, tailnet,
  relay (`Path/PathKind.swift`, `QuicDirectPathPolicy+Ranking.swift`).
- 1.5 s of silence on a direct path: refresh the relay bind, migrate back. Still silent 1.5 s later: new route
  (`QuicDirectPathPolicy.swift:98-117, 271-281`).
- Network change: new relay route, probed and moved onto (`ClientSession+CarryOver.swift:47-108`).
- Phone announces its global IPv6 addresses when `acceptsClientCandidates`, rechecks every 60 s; says
  `supportsDirectCandidates` in the hello (`ClientSession+QuicDirectPath.swift:46-62`, `+Connect.swift:214`).
- The moved path is shown (`PeeringKit/SessionPath.swift:23-28`); metering and quality ceiling stay on the
  dialled path (`Peering/Session/MacSession+Events.swift:38-42`, `MacSession+Quality.swift:10-29`).
- After a move off the relay an unanswered ping replaces the session after 2 s
  (`ClientSession+VideoWatch.swift:109`); no LAN redial for QUIC (`SessionModel+LANUpgrade.swift:9`).

Mac side: echo answered on the listener socket (`Quic/QuicListener.swift:146`), a new relay port is adopted by
connection id (`QuicListener.swift` `noteArrival`). No Mac or relay change is needed.

## What Android has
`android/quic` exposes only `migrateSource` and `isPathValidated`. `peering-quic` already has `probe_path`,
`migrate`, `path_events`, spare ids, so `windows/crates` needs no change.

## Steps
1. `core:session/path`: address scope, path kind, candidates, schedule, dialer policy, echo, mover.
2. `android/quic`: probe, migrate, path events, count only packets quiche took as hearing the peer.
3. `core:quic`: run the mover on the link thread; echo, knock, new relay route from a new socket.
4. `core:session/controller`: relay lookup, route renewal, announcement, hello flag, moved path, silence.
5. App: connection label.

## Tests
Port of `QuicDirectPathPolicy*Tests`, `QuicDirectPathIPv6Tests`; loopback link test (fake relay plus a fake
direct door in front of the host) for probe, move, fall back; `ClientSession` level tests with the scripted Mac.

## Not in scope
Carrying a LAN session onto the relay (`ClientSession+CarryOver.swift`), a separate item.
