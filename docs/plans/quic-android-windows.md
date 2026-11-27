# QUIC on the Windows host and the Android client

Written 2026-11-23. This is stages 7 and 8 of `docs/quic-transport.md`. Read that document first: it says why
QUIC, which library and what a session becomes. This one says how Windows and Android get there, in order, each stage
ending with its tests green.

## Where iOS is, and what that means here

The Mac host and the iPhone speak one QUIC connection per session (ALPN `peering/21`, quiche, pinned keys checked after
the handshake). The iOS work is still on branch `quic` with the TCP fallback, the stage 6 deletions and the relay deploy
open. Two consequences:

* A Windows host with no QUIC cannot serve the newest iPhone, and an Android client with no QUIC cannot reach the newest
  Mac, because the old TCP and TLS paths are going away. Both are blocked on this work, not merely behind.
* The target is a moving one. Every stage below starts by diffing against the Swift file it mirrors, and the Swift tests
  are the oracle for the behaviour.

## What iOS defines, and the ports must match byte for byte

* **Stream classes.** One unidirectional stream per class and direction. Id is `class * 4 + 2` for client initiated and
  `class * 4 + 3` for server initiated. Classes and urgency: control 0, pulse 1, terminal 3, agent 4, files 6
  (incremental). Priority can only be set after the first write.
* **Routing.** Picture, sound and direct pointer input (`videoFrame`, `videoChunk`, `audioFrame`, `directCommand`) go as
  datagrams, never on a stream. Ping and pong go on pulse. Terminal frames go on files when the payload's first JSON key
  is a file case, otherwise terminal. Agent and preview frames go on agent. Everything else goes on control.
* **Datagrams.** A whole encoded frame when it fits `max_datagram_payload`, otherwise `videoChunk` frames with parity
  (`group` follows measured loss) and a reassembler on the receiving side.
* **Config.** `peering/21`, idle timeout past the backgrounded silence limit plus 10 s, UDP payload 1350, 32 MiB
  connection window, 4 MiB stream windows, 64 bidi and 16 uni streams, 4 connection ids, datagrams 4096 each way, BBR2.
* **Never `verify_peer`.** It resets the verify mode and the server stops asking for the client certificate.
* **Spare connection ids** are issued once established and after every path event, or `probe_path` fails.
* **Relay.** The 16 byte video token goes in front of every packet sent to the relay's UDP port, and the end sends the
  bare token first so the relay learns where it is. The relay strips it.
* **Unsent bytes.** quiche takes stream data only up to the congestion window; the rest waits and is retried most urgent
  stream first.
* **Close.** Flush before closing, or a frame still buffered (the phone's `goodbye`) is lost.

## Gap found while planning

The Rust `MessageKind` and the Kotlin equivalent stop at `0x24`. iOS also has `directCommand` 0x25,
`directCandidates` 0x26, `controlPipe` 0x27, `stream` 0x28 and `goodbye` 0x29. A QUIC peer can send `directCommand` and
`goodbye` at any time, so both ports learn them first (stage 0). `controlPipe` and `stream` are deleted on iOS at stage 6,
so the ports only need to decode and ignore them.

## Toolchain limits on this Mac

* The Windows host binary cannot be built here (`ring`, `boring` and the Win32 crates need MSVC). The sans-IO QUIC crate
  is portable and is tested here on the macOS target; the Windows socket and platform glue is only compile checked here
  and must be run on a Windows PC. Each Windows stage says which tests ran where.
* Android: JDK 17, NDKs 25 to 27 are installed. `cargo-ndk` and the Rust Android targets need installing for stage 7.
  JVM unit tests load a host build of the same native library.

## Status (2026-11-23)

Windows host:

* Stage 0, 0b: done (new message kinds, `goodbye`, the parity layout).
* Stage 0c: done. `setParityGroup` and `setAudioEnabled` (protocol 21 commands) were missing from the Rust `RemoteCommand`, so a
  current iPhone sending either would have ended the session. Both are now decoded and handled.
* Stage 1: `peering-quic` has config and identity, connection, session, listener, path API and path measurements, 50 tests.
  Not ported: `Pacer` (packets are sent as quiche hands them over, ignoring its send times).
* Stage 2: done. Real UDP listener on the host's port, pin from the certificate, pairing and every command over the
  existing session code, stranger caps with a pinned phone past them, firewall rule for UDP.
* Stage 3: done. Relay allocations join the listener, token prefix and bare bind, relayed strangers capped at 4. Tested
  against a fake relay, not the real one.
* Stage 4: done except direct pointer input (`directCommand`), which the host does not advertise, so the phone sends input on
  the control stream. Picture and sound go as datagrams, the bitrate follows the measured path (`RateGovernor`), and the phone's
  measured loss sets the parity group.
* Stage 5: done. A phone changing network keeps its connection, up to as many moves as ids the host may issue (7 against
  Android, 3 against an iPhone, which declares 4). LAN addresses are announced once the phone is authorised.
* Stage 6: not done on purpose. The TLS listener, the lane crypto and the control pipe stay until the host has been run
  against a real iPhone, as this plan says.

Android client:

* Stage 7: done. `android/quic` (a `cdylib` over `peering-quic`, built for arm64-v8a and x86_64 with cargo-ndk, packaged in
  the APK by `:app:buildQuicAndroid`) and `:core:quic` (`QuicLink`, `QuicControlTransport`, 24 JVM tests that load a host build
  of the library). The identity is the Android Keystore's non-exportable key: the library calls back into Kotlin to sign the
  handshake, so no key bytes are ever given to it. The release build keeps the JNI names (`app/proguard-rules.pro`).
* Stage 8: done. The session dials QUIC and falls back to TLS on TCP when it does not answer (2.5 s on the LAN, 6 s through the
  relay). A QUIC session opens no second picture connection and no relay lane, sends `goodbye` when it ends, and follows the phone
  onto a new network instead of redialling. Not done on purpose: removing the TLS and lane code, which waits on a run against a
  real Mac and Windows host as this plan says.
* Stage 9: not applicable. Neither Android nor the Windows host sends session analytics.

Existing failure, not from this work: `FingerAndCursorTest > a touch drag follows zoom and pan` in the Android app fails
(`feature/remote`, picture rectangle maths); nothing in that package was changed.

Run: `cd windows && cargo test --workspace`, `cd android && ./gradlew --offline testDebugUnitTest :core:wire:test :core:session:test
:core:quic:test` (do not pipe either into `tail` and read its exit code).

Not run on this Mac: the Windows host binary (the platform crate compiles for `x86_64-pc-windows-msvc`), anything on a device or
emulator, and the real relay. The fake relay used in the tests follows the token rules in `docs/quic-transport.md`, not the
relay's own code.

## Stages

### Stage 0: wire catch-up (both platforms)

* Rust: add the five kinds to `MessageKind`, `from_byte`, and the swift_enum/framing tests; `goodbye` ends the session
  quietly in `session::dispatch` without the abnormal-close path.
* Kotlin: the same in `core/wire`, and in the session's frame handling.
* Tests: round trip every kind, golden bytes from the shared vectors, unknown kind still rejected, goodbye closes without
  an error report.

### Stage 0b: parity layout (both platforms, found by a stage 1 test)

iOS changed the parity chunk after the Rust and Kotlin ports were written: its body is now `length(4) + group(1) + xor`,
the receiver learns the group size from it (allowed 3 to 32, anything else is ignored), and a data chunk index may run up
to `count + ceil(count / 3)`. The ports assumed a fixed group of 10 with no group byte, so any picture with parity from a
current iOS or Mac peer would have been mis-rebuilt. Both ports now match, with tests for each group size, clamping,
out of range declarations and the byte layout. `ParityPolicy` (group from measured loss: 20, 10, 6, 4) is still to port
with stage 4.

### Stage 1: `peering-quic`, the sans-IO core (Rust, shared)

New crate `windows/crates/peering-quic`. No sockets, no async, no Windows APIs.

* `QuicConfig::new(identity)`: the quiche config above, TLS identity from the host's DER certificate and P-256 key.
* `Connection`: wraps `quiche::Connection`; `recv(packet, from, to)`, `poll_send()` with the pacing time, `timeout()`,
  `on_timeout()`, streams, datagrams, path events, `peer_certificate()`, `close()`.
* `Session`: stream class mapping and routing (above), a `FrameDecoder` per stream, unsent retry by urgency, datagram
  chunking with parity and reassembly, spare connection ids, completions as callbacks.
* `PathSample`, `RateGovernor`, `Pacer` ported from `QuicRateGovernor.swift` and `QuicPacer.swift`.
* Tests, all in memory with a simulated network (loss, reordering, delay, an address change) and a manual clock: the
  doc's "Done means" list as tests (file transfer does not delay input or ping, loss on one stream does not delay another,
  picture and sound never wait on each other), pin check after the handshake, a client without a certificate refused,
  unidirectional streams usable, priority set after first write, close flushes a buffered frame.

### Stage 2: Windows host listener (LAN)

* `peering-net`: one UDP socket on 51515 that demultiplexes by destination connection id (as `QuicListener.swift`),
  admission caps (half-open per source and in total with a 10 s deadline, nothing learned from packets quiche refused,
  bound on what a peer can buffer before its hello).
* Connect the accepted link to `peering-core::session` through the existing `ByteStream` port, so handshake, pairing
  and every command run unchanged above the transport. Pin the peer key after the handshake.
* Tests: handshake and pairing flow over `peering-quic` on loopback, strangers capped, a pinned phone past the caps,
  pairing prompt wording matches the Mac's.

### Stage 3: Windows host relay path

* Relay allocations join the one listener as extra routes; token prefix on send, bare-token bind, refresh while the
  session runs elsewhere.
* Tests against `relay/tests` (the relay's own end to end harness) with a QUIC client.

### Stage 4: Windows media and quality

* Video and audio leave through `Session::send` as datagrams; the lane's own sealing and replay window are bypassed for
  QUIC sessions. Encoder bitrate follows the governor, parity follows measured loss.
* Direct pointer input (`directCommand`) arrives as datagrams.
* Tests: fake capture and encoder through a simulated lossy link, bitrate steps down on delay, parity group follows loss.

### Stage 5: Windows paths and lifecycle

* LAN address announcement, path probing and migration (LAN over P2P over relay), goodbye, idle timeout and the
  liveness rules QUIC replaces.
* Tests: a session moves relay to LAN on the same connection with no new handshake.

### Stage 6: Windows cleanup

Delete the TLS listener, the lane's crypto and the control pipe once the stage 5 session has been run against a real
iPhone. Update `docs/protocol.md` and `windows/README.md`.

### Stage 7: Android native layer

* `android/quic`: a `cdylib` over `peering-quic` with a small JNI surface (create, recv, poll send, timeout, send frame,
  take frames, path sample, close), built for arm64-v8a, armeabi-v7a, x86_64 with `cargo-ndk`.
* Kotlin `QuicLink` in `core/session` with the socket on a `DatagramChannel`, a single dispatcher thread owning the
  connection, and callbacks marshalled to the session.
* Tests: JVM unit tests against a host build of the library (handshake, streams, datagram, close), plus instrumented
  tests for the socket on an emulator.

### Stage 8: Android client on QUIC

* Connect over LAN (Bonjour/NSD address) and relay with the token; pin check after the handshake; picture from
  datagrams into the existing decoder, input as `directCommand` datagrams, ping from QUIC.
* Path change on `ConnectivityManager` network callbacks is a migration, not a reconnect.
* Remove the TLS and video-lane code once verified on a device.
* Tests: the existing session suite re-run over an in-memory `QuicLink`, migration test, goodbye test.

### Stage 9: telemetry

`session_started` and `session_ended` gain time per path and migration counts on both platforms, matching iOS.

## Rules for every stage

* Tests are written first or alongside, named for the behaviour, no sleeps, nothing shared between tests.
* A stage is not done until the tests for it pass and what could not be run (Windows binary, a device) is said plainly.
* No commit without being asked.
