# One QUIC connection on every path

Status: on `main`, protocol 21. Every session is one QUIC connection on the Mac's single listener;
relay allocations join it as extra sockets. A session moves between LAN, direct paths and the relay
on that connection (ranked as in [Direct path](#direct-path), `QuicDirectPathPolicy`), including a
LAN session carried onto the relay when the phone leaves the network. A TCP carrier covers the relay
path only. Open: the stage 6 deletions (`ControlPipe`, the datagram lane's own crypto and the video
fallback are still in the tree).

## Why

Today a session is built from four transports: LAN TLS over TCP, relay TLS over TCP, the relay's
UDP datagram lane, and the direct (hole-punched) UDP path. Each fix has been for one combination of
them, and a change of path tears the session down and builds a new one. The results the user sees:

- a 2 to 3 second gap (picture and sound) when the phone moves between LAN, relay and direct;
- control traffic stalling behind one lost TCP segment on the relay;
- picture and sound queueing behind each other on whichever connection carries both;
- sessions dropping during path changes, with several layers each guessing at liveness.

The cure is one connection that owns reliability, ordering, priorities, congestion control and
path changes, on every path. That is QUIC. We use a real implementation rather than finishing our
own: the parts we keep hand-building (loss recovery, migration, congestion control) are exactly the
parts where hand-built versions keep needing patches.

## Library: quiche (Cloudflare)

- **Sans-IO.** quiche never opens a socket. We feed it received packets and send what it hands
  back, on our own socket. That keeps three things we need:
  - the relay's routing token in front of every datagram (the relay forwards by it, see
    `relay/src/udp_relay.rs`), added and stripped by us;
  - the hole-punched socket: the direct path is the same UDP socket that knocked, so the NAT mapping
    the punch made is the one QUIC uses;
  - a TCP fallback carrying the same QUIC packets length-prefixed, for networks that block UDP.
- **One implementation everywhere.** Rust crate for the Windows host and the relay's tests, a C API
  for Swift (iOS, macOS) and for Kotlin through JNI (Android).
- **Has what we use:** streams with priorities (RFC 9218 urgency), unreliable datagrams (RFC 9221),
  path probing and connection migration, BBR and CUBIC congestion control.

Considered and rejected:
- **Apple's Network framework QUIC.** It opens its own socket, so it cannot add the relay's token
  and cannot reuse the punched socket; the relay would have to route by address or connection id,
  and Android and Windows would still need another library. Two QUIC stacks to keep in step.
- **quinn.** Good, but its sans-IO layer has no C API, so Swift and Kotlin would need a binding we
  write and maintain.

## What a session becomes

One QUIC connection per session, the phone as client, the Mac (or Windows host) as server.

**Identity.** TLS 1.3 inside QUIC, with the keys we already pin. quiche verifies nothing itself
(`verify_peer(false)`); once the handshake is done each end reads the peer certificate and checks it
against the pin, exactly as the TLS connections do now. Pairing (commit, reveal, SAS) runs as the
first stream, unchanged above the transport.

**Streams (reliable, ordered each on its own).** One QUIC stream per class, carrying today's
`Frame`s, with priorities:

| Stream | Carries | Urgency |
| --- | --- | --- |
| pulse | ping and pong (the shown ping, and liveness), and the video and audio stream descriptions | 0 |
| control | hello, pairing, commands, input that is not direct, notices, clipboard, client state | 1 |
| terminal | terminal requests and events | 3 |
| agent | agent and web preview | 4 |
| files | listing, reads, writes, archives | 6, incremental |

Ping and liveness come from one place: QUIC's own idle timeout and path validation. The app's
silence watchdogs, `verifyStillAnswering`, the LAN-gone check and the video fallback policy go.

**Datagrams (unreliable, never retransmitted).** Picture, sound and direct pointer input, each with
its own small header (kind, sequence) so loss and order are judged per kind. Sending order is a
scheduler: input, then sound, then picture. Picture keeps its parity groups, and the parity amount
keeps following measured loss. QUIC's congestion controller sets the rate; the encoder's bitrate
follows what the controller allows instead of the fixed pacer.

**Paths.**
- LAN: straight to the Mac's LAN address over UDP. Bonjour discovery is unchanged.
- Relay: the relay's UDP port, token in front. The relay does not change.
- Direct: a candidate address of the peer (IPv6, router forward, punched IPv4 mapping, Tailscale),
  same socket. See [Direct path](#direct-path).
- TCP fallback: the relay's TCP connection carries length-prefixed QUIC packets. Same stack, same
  streams; only slower.

A session starts on whichever path answers first (LAN if reachable, relay otherwise), then probes
the others in the background and migrates to the best one that has earned it. A network change on
the phone is a migration, not a new session: no handshake, no new video key, no keyframe wait
beyond one asked for on the new path.

## Direct path

The phone (`QuicDirectPathPolicy`, role dialer) checks and moves; QUIC lets only the client
migrate. The Mac (role listener) knocks and follows wherever the phone's packets come from. The
runner for one session is `QuicDirectPath`, the "mover".

- **Candidates carry a path kind.** A `Candidate` (`RemoteCore/Path/Candidate.swift`) is an address
  and a `PathKind` decided once from where the address came from: private is `lan`, global native
  IPv6 is `ipv6`, a public IPv4 is `forward` when the Mac announced it and `punched` when the relay
  or the peer's own packets showed it, a Tailscale address is `tailnet`.
- **Ranking** (`PathKind.rank`, ICE's pair priority): LAN > IPv6 > router forward = punched IPv4 >
  Tailscale > relay. A path of higher rank replaces the one in use once it has earned the move
  (below); rank alone moved a session four times in two seconds.
- **Echo, then probe.** Only an address that answered a `DirectProbe` echo is handed to quiche to
  validate; probing a silent address stalled the live path for seconds at a time.
- **A path earns the move** (`PathStanding`, kept by the mover and handed to the mover that
  replaces it). Outside the cases here an address's first echo answer is enough. For 10 s after a
  silence moved the session to the relay (the hold-down) only a proven address is moved onto,
  because the network that dropped one path is usually still changing. Proven is every echo
  answered for 3 s, twelve in a row at four a second; an echo with no answer after 1 s breaks the
  run. The path that went silent (a direct one, or the dialled one a carry-over left) rests for
  10 s, doubled each time it does so again up to 240 s, so a path that flaps is tried less and
  less; for 120 s after a rest it must still prove itself, and then its record is clean. Two
  moves onto better direct paths are kept 10 s apart, so a session does not climb the ranks one
  path at a time; the LAN is exempt, since arriving home is the one move worth making at once.
  An address whose echoes take more than half as long again plus 50 ms than the path in use is
  not probed, so rank does not trade a fast path for a slow one. The rest, the proof and the
  spacing are checked again when quiche reports the path validated. A network change forgets
  the answers and the spacing but keeps the rests and the hold-down: iOS reports several changes
  in one walk out of Wi-Fi range, which is when a path that just went silent answers once more.
- **Back to the relay on silence.** A direct path that delivers no packet for one second plus four
  of its round trips, never under 1.5 s and never over 4 s
  (`CarryOverPolicy.silenceBeforeCarrying(roundTrip:)`), is left for the relay, whose route is kept
  warm for this. The figure follows the round trip so a slow path is not taken for a dead one.
- **What the Mac announces** (`HostServer+Quic.swift`, `HostCandidates.select`): its private
  addresses, then global IPv6 ones with the address it actually sends from first (on macOS the
  newest temporary address), then Tailscale tunnel addresses, at most four of each, all on the
  listener's port; then the router forward, if any. That forward is one public IPv4 at most.
- **Recheck every 60 s.** `QuicDirectPathPolicy.candidateRecheckInterval` asks each end to reread
  its own addresses, so a rotated temporary IPv6 address is announced; the Mac sends a list only
  when it changed, and again on every network change.
- **Router forward.** The Mac asks its router to forward the QUIC listener's port over UPnP,
  NAT-PMP or PCP (`PeeringHost/Network/QuicPortMapping.swift`, `UDPPortMapping.swift`) and
  announces the public `host:port` it was given, which a phone behind a NAT that never punches can
  reach.
- **Replies leave from the address a packet arrived at.** The listener is bound to `[::]`, where
  the kernel would pick the newest temporary address as source; a phone that asked the stable one
  would drop the answer. `Quic/PacketInfo.swift` reads each packet's destination (IPV6_PKTINFO) and
  sends the reply from it.
- **Knocks from every global IPv6 address.** The Mac's knock toward the phone is sent once from
  each of its global IPv6 addresses (`QuicListener+RelayPorts.swift`), since a router admits the
  phone only toward the address a knock left from.
- **Tailscale.** An address in `100.64.0.0/10` is taken as Tailscale only when this device has a
  Tailscale tunnel address of its own (`AddressScope.isTailnet`); otherwise that range is a
  carrier-grade NAT and the address is treated as LAN. Addresses in `fd7a:115c:a1e0::/48` are
  always Tailscale.
- **NAT classes.** Each end classifies its own NAT with two public STUN servers (`NATMapping`:
  easy, hard, address_varies, open, no_ipv4, unknown) and reports it in analytics, to choose the
  next fix from data.

## What gets deleted

All of it goes once QUIC carries every session; nothing is kept "for old peers", because protocol
21 forces an update.

- The hand-built streams engine: `Streams/` (`StreamMux`, `StreamTransport`, `StreamRouting`,
  `StreamLaneLink`, `StreamFrame`, `StreamID`), `MessageKind.stream`, the `supportsStreams` flags.
- `ControlPipe*` and `ControlPipeSplice` (TLS over UDP).
- The datagram lane's own crypto: `VideoDatagramSealer`, `VideoDatagramOpener`'s AEAD,
  `VideoReplayWindow`, `VideoKeySchedule`, `videoKeyRequest` / `videoKey`.
- `directProbe` sealing (QUIC path validation does it).
- The separate video TCP connection and `ConnectionRole`, `VideoChunk` (control-channel video
  fallback), `videoTransport` requests and `VideoFallbackPolicy`.
- `AudioSendQueue`, the `sending` gate, the urgent send, and LAN audio on the control connection.
- The LAN TCP listener and the LAN-to-relay dial race; `LANUpgrade` becomes "probe the LAN path and
  migrate".

## Work, in order

Each stage ends with its tests passing, both Apple apps building, and the user trying it on a
device. Nothing is merged half-wired.

1. **Spike (go / no-go).** quiche built as an xcframework for iOS and macOS, a C shim, a handshake
   between phone and Mac with pinned keys, one stream and datagrams, through the relay's UDP port
   with the token, and over the direct path. Measured: handshake time, datagram rate, migration
   from relay to direct. Also checked: binary size, BoringSSL living beside swift-crypto's prefixed
   copy, App Store build. If any of these fail, we stop and decide again.
2. **`QuicSession` in RemoteCore.** Swift wrapper over the C API: socket I/O, timers, streams as
   frame channels, datagrams, path list, migration. Tests run sans-IO against a simulated network
   with loss, reordering, delay and an address change, with no sleeps.
3. **Client and host on QUIC, relay path only.** Handshake, pairing and every stream above;
   picture and sound as datagrams. The old relay transports still exist but are not used by a
   protocol 21 pair.
4. **All paths.** LAN over UDP, direct, TCP fallback, migration between them, and the app's path
   indicator driven by the migrated path.
5. **Congestion-driven quality.** Encoder bitrate from the controller, parity from loss.
6. **Delete** everything in the list above, and update `AGENTS.md`.
7. **Windows host** on the quiche crate.
8. **Android client** on quiche through JNI.
9. **Telemetry.** `session_started` / `session_ended` gain time per path (lan, relay, direct, tcp
   fallback) and migration counts, so PostHog shows how devices actually connect.

## Done means

- Turning Wi-Fi on or off mid-session changes path with no new session and no gap in sound longer
  than one round trip on the new path (measured from the device logs, not judged by ear).
- A file transfer does not delay input, ping or sound (test with the simulated network).
- Loss on one stream does not delay another (test).
- Picture and sound never wait on each other (test).
- The relay's UDP code is unchanged; its TCP code only carries the fallback.

## Risks

- **FFI and memory.** A C API across Swift and Kotlin; every buffer's ownership is explicit and
  tested.
- **Battery and CPU on the phone** from userspace QUIC at video rates. Measured in the spike.
- **Networks that throttle UDP.** Throttling shows as loss and the controller backs off. Blocking is
  covered by the relay's TCP carrier: the phone pings the relay over UDP when a relayed session
  starts, and with no answer in 1.5 seconds (and nothing else heard from it) it carries the same
  QUIC packets over TCP to the relay's control port, framed with a two byte length
  (`RelayStreamCarrier`, `stream_bridge` in the relay). The relay host forwards only three IPv4
  ports, so 443 is not available; a network that allows nothing but 80 and 443 still fails.
- **Size of the change.** Stages 3 to 6 touch every connection path. Each stage ships working, and
  the user tests each one before the next starts.

## Judging liveness across a network change (2026-12-09)

Two drops in one Wi-Fi to cellular walk, read from both ends' logs, set these rules.

**What the logs showed.** Each time the phone moved (LAN, then relay, then direct), the Mac followed
at once and the new path carried traffic both ways: the Mac heard the phone every few milliseconds
and sent 8 MB of picture that the phone decoded. Yet no pong reached the phone, for 1.4 s in one
drop and 20 s in the other, and a redial fixed it within two seconds. Which half of the ping round
trip goes missing is not known yet: both ends now log a gap (`a ping from the phone after Xs
without one` on the Mac, `a reply from the Mac after Xs without one` on the phone), and the next
walk with both logs answers it.

**Rules.**

- **The card goes up when a move starts.** A move restarts the silence check, so a stall was
  reported only 1.5 s after the move began, and not at all while old frames arrived. A move off the
  LAN now raises the reconnecting card itself (`CarryOverPolicy.raisesStallAsMoveStarts`); it comes
  down, as before, once the Mac has answered and the link stayed healthy.
- **A moving picture hides a short pong delay, not a long one.** Past 3 s without a pong the card
  shows even while the picture moves (`ControlSilence.showsStall`): taps ride the control channel,
  so a moving picture with dead input must not look healthy.
- **Pictures keep a silent session for 8 s, not 20.** Pictures with no pong for 8 s is a stuck
  control channel, and the session redials (`ControlSilence.pictureCeiling`). The 20 s ceiling
  stays for a move under way. The longer allowance dated from pongs queueing behind keyframes;
  pongs now ride their own stream at urgency 0.

- **Two heartbeats: one per question.** The ping on the control stream asks whether that stream
  moves; a `pathPing` sent as a QUIC datagram asks whether the route carries both ways, and is
  answered as a datagram. A path pong counts as evidence the way a picture does (it keeps a silent
  session up to 8 s and hides the card for 3 s), and also works on a still screen where no picture
  comes. Sent only to a host that sets `ServerHello.answersPathPings`; an older Mac cannot read the
  kind. A path pong queues behind the picture's datagrams, so it measures the route as the picture
  sees it, not an empty one.
- **Host candidates, as ICE has them.** Each end tells the other its own addresses in a
  `directCandidates` frame on the control stream (what the Mac sends is listed under
  [Direct path](#direct-path)); the phone sends its global IPv6 ones on its socket's port, once
  ready and again with every new mover. The phone sends only to a host that sets
  `ServerHello.acceptsClientCandidates`: an older Mac ends the session on a kind it does not
  expect. The phone checks the Mac's addresses (echo, then probe) and the Mac knocks on the
  phone's IPv6 ones from the listener's own socket, so both firewalls hold the pair open; IPv6
  needs no NAT punched, which is what carrier-grade NAT on both ends prevents over IPv4. A better
  ranked path replaces the one in use once it has earned the move
  ([Direct path](#direct-path)). The relay stays IPv4 only: its name is a CNAME to the shared
  host, whose address moves, so it cannot also carry an AAAA.
- **A kick after every move.** Whichever end changes path (`migrate`) or sees the peer change it
  (peer-migrated event) sends an ack-eliciting packet at once, so what the switch lost is found
  within one round trip instead of after a retransmit timeout.
- **quiche's own counters in the heartbeat line** on both ends (packets lost, spurious losses,
  packets and stream bytes resent, datagrams each way, paths), so a stuck stream shows as resent
  stream data that never lands, or as nothing resent at all.

**Looked at and not done.**

- **"Any packet means alive"** (Mosh's model: the server answers wherever the latest authenticated
  packet came from, and nothing is a connection to lose). The Mac already follows the phone this
  way. But on the phone a packet proves the path, not the control channel: in the 20 s drop packets
  kept arriving while input went nowhere. Liveness stays judged by pongs; packets only tell a stuck
  channel from a dead path.
- **Replacing the control-stream ping with a datagram one.** Done as a second heartbeat instead
  (above): replacing it would hide a stuck stream, the very fault seen.
- **Reopening a fresh control stream instead of redialling** when the route answers and the stream
  does not. Both ends would have to agree on new stream ids mid-session, a wire change on both
  sides, while a redial already recovers in about two seconds. Worth it only if the gap lines and
  counters show the stream itself sticking after the kick above.
- **Starting the move from the path monitor or a send error.** iOS reported the interface change
  about 5 s late in the walk; once it reports, `restartDirectPaths` already carries the session at
  once. A send error is no earlier sign: with cellular up, a packet to the Mac's LAN address leaves
  over cellular instead of failing.
- **Multipath (both interfaces at once, as Apple's multipath TCP does)** would remove the gap
  entirely, but quiche 0.24 has no multipath. Tailscale's pattern (keep the relay warm, trust a
  direct path only for a while after a confirmed reply) is already how `QuicDirectPathPolicy`
  works.
