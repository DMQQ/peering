# Glossary

The words the code uses for Peering's domain. Paths are under `apple/` unless they say otherwise.

**Session.** One connection between a phone (client) and a computer (host), from handshake to end. Since protocol 21 it is one QUIC connection that can move between paths without being rebuilt.

**Relay.** The `peeringd` server (`relay/`) that introduces two devices by signalling and copies bytes it cannot read when they cannot reach each other directly. It never sees the TLS session or the video key.

**Splice.** The relay joining the two sockets that presented the same token, so their bytes flow to each other (`relay/src/counted_stream.rs`). The byte and time totals of a session are counted on the splice.

**Relay time (metered).** Seconds a client ID spends on relayed sessions, counted against a daily window (`RelayAllowance`, `relay/src/quota.rs`). LAN sessions spend nothing; a relayed session that moved to a direct path keeps spending until the relay stops splicing it.

**LAN.** The network both devices share. Found by Bonjour; the best ranked path.

**Direct path.** Any path that carries the picture without the relay in the middle: IPv6, a router forward, a punched IPv4 mapping or Tailscale. The badge reads "P2P" (or "Tailscale").

**Candidate.** An address the peer may be reached at, with the path kind it would be (`RemoteCore/Path/Candidate.swift`). The kind is decided once, from where the address came from.

**Path kind.** How a session's picture reaches this end (`RemoteCore/Path/PathKind.swift`): `lan`, `ipv6`, `forward`, `punched`, `tailnet`, `relay`. Ranked LAN > IPv6 > forward = punched > Tailscale > relay.

**Session path.** Two facts about a session kept apart (`PeeringKit/SessionPath.swift`): how it was dialled (what the relay meters) and where its picture flows now (what the screen shows).

**Host candidates.** An end's own addresses (private, global IPv6, Tailscale), offered to the peer in a `directCandidates` frame, as ICE does (`RemoteCore/Quic/HostCandidates.swift`). The Mac also appends its router forward.

**Knock.** A packet the Mac sends toward the phone's address so its own NAT or IPv6 firewall lets the phone's packets in. Sent from each of the Mac's global IPv6 addresses.

**Echo probe.** A twelve-byte question and answer sent beside QUIC traffic on the same socket (`RemoteCore/Quic/DirectProbe.swift`). Only an address that answered it is handed to quiche to validate as a path.

**Mover.** `QuicDirectPath`: runs `QuicDirectPathPolicy` for one session, asking the relay where the peer is, knocking, probing, and moving the connection onto the best validated path.

**Carry-over.** Moving a QUIC session that began on the LAN onto the relay when the LAN goes silent, instead of ending it (`RemoteCore/CarryOverPolicy.swift`).

**Router forward.** A port mapping the Mac asks its router for over UPnP, NAT-PMP or PCP, forwarding the QUIC listener's port (`PeeringHost/Network/QuicPortMapping.swift`). Path kind `forward`.

**NAT mapping classes.** How this end's NAT maps a UDP socket, as two STUN servers see it (`RemoteCore/NAT/NATMapping.swift`): `easy` (one public port per socket), `hard` (a port per destination), `address_varies` (a different public address per destination), `open` (no NAT), `no_ipv4` (no IPv4 route), `unknown` (no answer).

**Live Activity.** The Lock Screen and Dynamic Island card for a live session. Its path is worded as `lan`, `relay` or `direct` only, since shipped phones decode just those three (`PeeringKit/LiveActivityTruth.swift`).

**session_ref.** A random eight hex character tag the phone puts in its hello, so one connection can be matched across both ends' analytics (`PeeringKit/SessionRef.swift`). Names an attempt, never a device or person.
