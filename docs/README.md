# Documentation index

Where the code and a document disagree, the code wins. Domain words are defined in [../GLOSSARY.md](../GLOSSARY.md); repo traps and working notes are in [../AGENTS.md](../AGENTS.md).

## Wire protocol and transport

- [protocol.md](protocol.md): the contract between client, host and relay; for anyone writing a peer (Android, Windows) or changing the wire. Its heading says version 20; `ProtocolInfo.version` is 21, so check sections against `RemoteCore`.
- [protocol/video.md](protocol/video.md): video and audio lanes, frame and datagram layout; for implementers of a decoder or encoder side.
- [protocol/relay.md](protocol/relay.md): relay signalling, tokens and UDP forwarding; for relay and client implementers.
- [protocol/keymap.md](protocol/keymap.md): macOS keycode mapping for the Windows host and Android client.
- [protocol/vectors/README.md](protocol/vectors/README.md): shared test vectors for the Kotlin and Rust ports and how to regenerate them.
- [quic-transport.md](quic-transport.md): why one QUIC connection per session, its streams, datagrams, the direct path design and liveness rules; for anyone touching connection, path or streaming code.
- [lane-streams.md](lane-streams.md): independent streams over the pre-QUIC datagram lane (`ControlPipe`). Superseded by QUIC streams; kept while that code remains in the tree until stage 6.

## Analytics

- [analytics-events.md](analytics-events.md): every PostHog event and property the iPhone app and Mac host send; for anyone adding an event or reading the dashboards.

## Operations and relay

- Relay build, deploy and configuration live in [../relay/README.md](../relay/README.md); the signalling contract is [protocol/relay.md](protocol/relay.md).
- [TODO.md](TODO.md): on-device checklist written 2026-10-13 for the owner. Status unclear: several items predate QUIC and plan removal; linked from `android/README.md`.

## Plans

- [plans/android-and-windows.md](plans/android-and-windows.md): plan for the Android client and Windows host. Finished as a plan: both ports exist; on-device verification is still open.
- [plans/android-and-windows-tasks.md](plans/android-and-windows-tasks.md): task breakdown for those ports, status per line. Mostly done; a few rows open.
- [plans/quic-android-windows.md](plans/quic-android-windows.md): stages 7 and 8 of the QUIC work. Built and committed (`peering-quic`, `android/quic`); not run on a device.
- [plans/quic-android-windows-todo.md](plans/quic-android-windows-todo.md): follow ups for that port. Partly superseded (the work is committed); the "needs a real machine" items are open.
- [plans/interop-android-mac.md](plans/interop-android-mac.md): on-device checklist, Android against the Mac host. Not run yet.
- [plans/android-agents-gaps.md](plans/android-agents-gaps.md), [plans/android-files-gaps.md](plans/android-files-gaps.md), [plans/android-files-visual-gaps.md](plans/android-files-visual-gaps.md), [plans/android-session-panels-gaps.md](plans/android-session-panels-gaps.md), [plans/android-remaining-parity-gaps.md](plans/android-remaining-parity-gaps.md): Android gap lists against the iPhone, per area, with row statuses. Mostly closed, some rows open; current status unclear without a device pass.
- [plans/android-agents-parity.md](plans/android-agents-parity.md), [plans/android-connect-parity.md](plans/android-connect-parity.md), [plans/android-session-parity.md](plans/android-session-parity.md), [plans/android-terminal-parity.md](plans/android-terminal-parity.md): element by element mapping of iPhone screens to Android code; reference for Android UI work.
- [plans/android-animations-audit.md](plans/android-animations-audit.md): every Android animation and the `Motion` system that replaced ad hoc values. Finished audit; reference.
- [plans/android-ui-audit.md](plans/android-ui-audit.md): every clickable Android element and its handler and test. Finished audit; reference.

## Reviews and research

Point-in-time readings, dated inside. Whether each finding has since been fixed is status unclear unless the document says so; check the code before acting on one.

- [reviews/android-code-review.md](reviews/android-code-review.md), [reviews/windows-code-review.md](reviews/windows-code-review.md): standards and spec reviews of each port (2026-10-12).
- [reviews/android-feature-parity.md](reviews/android-feature-parity.md), [reviews/windows-feature-parity.md](reviews/windows-feature-parity.md): feature parity audits against the Apple apps (2026-10-13).
- [reviews/recent-changes-code-review.md](reviews/recent-changes-code-review.md): review of 166 commits after `fa01abbc` (2026-10-13).
- [reviews/resilience-review.md](reviews/resilience-review.md): safety guards and retry handling across all five components (2026-10-12).
- [reviews/relay-performance-review.md](reviews/relay-performance-review.md): read-only performance review of `peeringd` v0.2.12.
- [reviews/localization-audit.md](reviews/localization-audit.md), [reviews/android-localization-review.md](reviews/android-localization-review.md): string coverage audit for `apple/` and Android strings for native speaker review.
- [research/remote-desktop-competitor-features-2026.md](research/remote-desktop-competitor-features-2026.md): competitor feature survey (2026-09-16); for product planning.

## SEO

- [seo/keyword-research.md](seo/keyword-research.md): keyword research for getpeering.app and suggested pages (2026-11-02); for site work in `relay/site/`.

## Archive

- [archive/mac-host-patch.md](archive/mac-host-patch.md): proposal for the platform and codec hints. Finished: applied in commit a50f539.
