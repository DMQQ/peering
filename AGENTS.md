# Peering: agent working notes

The app was briefly called MacCast in its first three days. Strings from that name that still ship
(the `MacCast-Pairing-*` protocol domains, the `maccast-*` PostHog service names, the probe identifiers
`pl.dmq.maccast.*`) are kept on purpose: changing them breaks pairing or persisted state.

Everything a fresh agent needs that is **not** derivable from reading the source. Written
2026-09-14 by the agent that built the bulk of the system. If you are picking this up cold,
read this top to bottom before touching anything, several of the traps below cost hours.

---

Contents: [1. What this is](#1-what-this-is) · [2. Commands](#2-commands-that-actually-work) ·
[3. Verification tooling](#3-verification-tooling) · [4. Architecture](#4-architecture) ·
[5. Traps](#5-traps-read-this-section-twice) · [6. Current status](#6-current-status-as-of-2026-09-14) ·
[7. Product behaviours](#7-product-behaviours-worth-knowing-before-fixing-them) ·
[8. Working agreements](#8-working-agreements) · [Widgets, watch and routines](#widgets-watch-and-routines) ·
[QUIC transport](#quic-transport) · [QUIC on Windows and Android](#quic-on-windows-and-android) ·
[9. Reference](#9-reference). Domain words: [GLOSSARY.md](GLOSSARY.md).

## One route per action

Several places offer the same action. Each goes through one method, so they behave alike; a new entry
point calls it rather than repeating its steps.

- Open an app: `SessionModel.openApplication` (`toggleApplication` where a second tap gives the screen back).
  Only this records that a launch is awaited, which is how the phone learns which window it is shown.
- An app's menu: `SessionModel.appActions`. Anything that can lose work sets `destructiveRequest`.
- Screens and desktops: `showMainDisplay`, `showDesktop`, `followDisplay`, `closeMosaic`.
- Moving the picture: `movePicture`, into `PictureViewportMachine` (the frozen picture of a switch included).

## 1. What this is

A cross-platform remote desktop system:

- **`PeeringHost`**: a macOS app that captures the screen, encodes it, and injects synthetic
  input. Non-sandboxed on purpose (a sandboxed app cannot post `CGEvent`s into other apps,
  which is the entire function of the app, so the Mac App Store is not a target).
- **`Peering`**: an iOS app that renders the stream and sends gestures/keystrokes back.
- **`RemoteCore`**: a local Swift package with everything shared: framing, protocol,
  crypto, coordinate mapping.

Communication is over local Wi-Fi. The design goal that drives most decisions: **the Mac is
recognised across networks with no user interaction after the first pairing.**

### Targets

`xcodebuild -list -project Peering.xcodeproj`:

```
Targets: Peering (iOS), PeeringTests, PeeringUITests, PeeringHost (macOS)
Schemes: Peering, PeeringHost, RemoteCore
Packages: swift-certificates 1.20.0, swift-crypto 4.5.2, swift-asn1 1.7.2, RemoteCore (local)
```

The project uses `PBXFileSystemSynchronizedRootGroup` (objectVersion 77), so **new `.swift`
files under a synced folder need zero pbxproj edits.** Do not hand-write file entries into
build phases.

---

## 2. Commands that actually work

```bash
# Build the iOS client for the physical device
xcodebuild -project Peering.xcodeproj -scheme Peering \
  -destination 'id=<device-id>' build

# Build/run the host
xcodebuild -project Peering.xcodeproj -scheme PeeringHost -configuration Debug build
open ~/Library/Developer/Xcode/DerivedData/Peering-*/Build/Products/Debug/Peering.app

# RemoteCore unit tests (100 tests, 14 suites, all green as of 2026-09-14)
cd RemoteCore && swift test

# Install + launch on the connected iPhone
#
# NOTE: the path is Release-iphoneos, not Debug-iphoneos. The Peering scheme's Run action builds
# the Release configuration, so a plain `xcodebuild ... build` writes Release-iphoneos and leaves
# any Debug-iphoneos directory untouched: installing from Debug therefore silently reinstalls a
# build from some *earlier* session, which looks exactly like your changes not being there. Check
# `ls -l` on the product before installing if in doubt. (`devicectl list devices` for the current
# UDID; it is per-machine and does change.)
xcrun devicectl device install app --device <device-id> \
  ~/Library/Developer/Xcode/DerivedData/Peering-*/Build/Products/Release-iphoneos/Peering.app
xcrun devicectl device process launch --device <device-id> \
  pl.dmq.peering

# Read the host log  (NOTE: /usr/bin/log explicitly: see trap #1)
/usr/bin/log show --last 5m --style compact \
  --predicate 'subsystem == "pl.dmq.peering.host"'
```

**Always build with `-scheme`, never `-target`.** With `-target` the build settings that make
the targets work (notably `INFOPLIST_KEY_*`) are not applied.

Log subsystems are `pl.dmq.peering.host` (the Mac) and `pl.dmq.peering` (the phone), categories
`session`, `video`, `capture`, `encoder`.

---

## 3. Verification tooling

This project has a script client that can prove almost everything without the iOS UI. **Use
it.** Phases 1–5 of the plan were all verified with it before any iOS UI existed.

### `apple/Tools/run-probe.sh`

Builds, **signs**, and runs `apple/Tools/PeeringProbe`. The signing step is load-bearing, not
housekeeping, read the comment at the top of the script before you change it.

```bash
apple/Tools/run-probe.sh --drive --accept --id probe-client-2
apple/Tools/run-probe.sh --hold-drop 55 --accept --id probe-client-2
apple/Tools/run-probe.sh --video-recv --video-recv-seconds 5 --accept --id probe-client-2
apple/Tools/run-probe.sh --browse                    # Bonjour discovery only
apple/Tools/run-probe.sh --reset --id probe-client-3 --accept   # force a fresh identity + pairing
```

Full flag list: `apple/Tools/run-probe.sh --help`. Highlights: `--drive` (moves the real cursor and
verifies it lands), `--type` / `--key` / `--combo` / `--space` (injection), `--flags LABEL`
(prints held modifiers, use it to prove nothing is stuck), `--video` / `--video-only` /
`--video-recv`, `--switch-to src@seconds`, `--catalog`, `--find`.

### `apple/Tools/activity.sh [seconds]`

Drives the cursor in a Lissajous path (incommensurate axes, so the picture never settles into
a loop the encoder compresses away) and restores it on exit. **Any test of frame ordering,
frame rate, or queue depth needs the screen moving**, see trap #7. Run it in the background
across the measurement:

```bash
apple/Tools/activity.sh 20 & sleep 2; apple/Tools/run-probe.sh --video-recv --accept --id probe-client-2
```

### The regression sweep

The full sweep that was green at the end of the build:

```bash
ID="--accept --id probe-client-2"     # NOTE: see trap #3 about shell quoting
apple/Tools/run-probe.sh $ID --drive
apple/Tools/run-probe.sh $ID --hold-drop 55
apple/Tools/run-probe.sh $ID --hold-button-drop 0
apple/Tools/run-probe.sh $ID --type "hello" --combo cmd:0 --space right --flags AFTER
apple/Tools/run-probe.sh $ID --catalog
apple/Tools/run-probe.sh $ID --video-recv --video-recv-seconds 5
apple/Tools/run-probe.sh $ID --video-only          # expects refusal
apple/Tools/run-probe.sh $ID --switch-to window:NNNN@1 --switch-to application:NNNN@2 ...
```

### `apple/Tools/HostTests`

A Swift package of tests for host rules that need the host's own types and so cannot move to
`PeeringKit`. `Sources/HostSources` holds symlinks to files in `apple/PeeringHost` (today
`Network/HostEvent.swift` and `HostEvent+Origin.swift`), never copies: a test of a copy proves the
copy. Link a file only if it compiles without the rest of the app, and extract the rule into a
small type first if it does not. The package has no dependencies, so a linked file may import
only system frameworks, not `PeeringKit` or `RemoteCore`.

```bash
swift test --package-path apple/Tools/HostTests     # also run by apple/Tools/check.sh
```

Host rules that need no host type live in `apple/PeeringKit/Sources/PeeringKit/Host/` and are
tested in `PeeringKitTests`, which is the first choice.

---

## 4. Architecture

### Wire protocol (`RemoteCore`)

**Framing, built first, because every command depends on it:**

```
┌──────────────┬─────────┬─────────────────────┐
│ u32 length   │ u8 kind │ payload (length-1)  │
│ big-endian   │         │                     │
└──────────────┴─────────┴─────────────────────┘
```

`FrameDecoder` accumulates bytes and emits whole frames. Hard 16 MiB length cap enforced
**before allocating**, otherwise a corrupt length field is an instant memory-exhaustion DoS.

**What a peer sent that this build has no name for is skipped, not fatal.** A frame of an unknown
kind is stepped over (`FrameDecoder.drainKnown(skipped:)`), a message with an unknown case or
required enum value is dropped (`MessageCodec.decodeIfKnown`), and an unknown value in an optional
field or a list costs only that field or element (`WireEnum`). Both hellos say so with the optional
`skipsUnknownMessages`, read back as `peerSkipsUnknownMessages` on `ClientSession` and as
`capabilities.skipsUnknownMessages` on `HostSession`.
A new command or kind goes without a capability flag only to a peer that set it: the build that
cleared App Review and the Android and Windows builds from before the flag still close on one. `ProtocolInfo.version` stays 21.

**Two TCP connections, not one**, control and video. Sharing one stream causes head-of-line
blocking: a 200 KB keyframe sits in front of the next mouse move. Control latency is what a
user feels. One `NWListener` on **port 51515** accepts both; the first frame declares the role.

Protocol version history and the current bump (v21, file checksums): [wiki/PROTOCOL-V21.md](wiki/PROTOCOL-V21.md).

**Handshake:** `clientHello` → `serverHello` → TLS → SAS pairing (unpaired) or pin check
(paired). Then sealed.

### Security design (all of this is deliberate; don't "simplify" it)

- **TLS 1.3 with a runtime-generated self-signed identity**, minted on the host and pinned by
  the client. Self-signed is not weaker than CA-signed *provided the client pins*, if
  anything stronger, since there is no CA to coerce.
- **TLS-PSK was considered and rejected**, and the reason is worth keeping: the only workable
  PSK suite is TLS 1.2-only and is plain PSK with **no (EC)DHE**, so no forward secrecy. A
  passive eavesdropper recording one handshake could brute-force a 6-digit PIN offline (10⁶
  HMACs is instant). That disqualifies it for a PIN-based scheme.
- **Pairing is SAS / numeric comparison** (the Bluetooth LE model), *not* a typed PIN. A typed
  6-digit PIN used as a client→host proof is offline-brute-forceable by an active attacker
  during first pairing: the attacker substitutes their own identity, receives the PIN-derived
  MAC over *their* transcript, and grinds all 10⁶ candidates offline. With SAS the two screens
  show 6 digits derived from the handshake transcript and the user confirms they match, an
  active MITM now succeeds with probability 10⁻⁶ per attempt and cannot grind offline.
- After pairing the host's long-term identity key is pinned in the **iOS Keychain** with
  `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`; later connections need no interaction.
- Post-pairing client→host auth is **mTLS** (`sec_protocol_options_set_challenge_block`), not
  an app-layer bearer token.
- Client pins the server's **SPKI**, not leaf bytes, so the cert can rotate without re-pairing.
- Transcript hashing must be in a **fixed agreed order** and cover every exchanged field, or
  the comparison is meaningless. Comparisons are **constant-time** (Swift's `Data ==`
  short-circuits). Both are pinned by unit tests.

**The SAS pairing is automatable from the client side**, `handlePairConfirm` on the client
acts on the *client's* `pairConfirm` frame; the host merely displays its code. That is why the
probe's `--accept` works, and it is not a hole (the client is the one being asked to confirm).

### Capture sources

```swift
public enum CaptureSource: Codable, Sendable, Hashable {
    case display(UInt32)       // CGDirectDisplayID raw value
    case application(Int32)    // pid_t, all that app's windows, composited
    case window(UInt32)        // CGWindowID raw value
}
```

Platform-neutral raw values **on purpose**, `CGDirectDisplayID`/`CGWindowID` live in
macOS-only headers; using them directly breaks the iOS build. Same reason `RemoteCore` speaks
`UInt16` keycodes and `UInt` modifiers rather than `CGKeyCode`/`NSEvent.ModifierFlags`.

One `CaptureSourceResolver` owns the translation to `SCContentFilter`, so the rest of the
pipeline never switches on source kind. The catalogue is **live**, re-enumerated on
`NSWorkspace` launch/terminate and `didChangeScreenParametersNotification`.

### Streaming pipeline

- **Capture (host):** `SCShareableContent` → `SCDisplay` by `CGDirectDisplayID` →
  `SCContentFilter(display:excludingWindows:)`. `queueDepth` **2–3** (default 8 is the primary
  latency knob). `captureResolution = .nominal`. `pixelFormat = '420v'` (the encoder's native
  input, skips a colour conversion). Do **not** use `scalesToFit`.
- **Encode:** `VTCompressionSessionEncodeFrameWithOutputHandler`, the only variant whose
  callback is `CM_SWIFT_SENDABLE`, which is the crux of making it work under Swift 6 strict
  concurrency. `AllowFrameReordering` **defaults to `true` and must be set `false`** (B-frames
  add latency). Plus `EnableLowLatencyRateControl`, `RealTime`, `ExpectedFrameRate`,
  `PrioritizeEncodingSpeedOverQuality`. H.264 to start; codec is behind an enum.
- **Parameter sets** live in the format description attached to the output sample buffer, not
  in the sample data. Keep **AVCC** (4-byte length-prefixed NALUs), that is what VideoToolbox
  emits and what the client needs.
- **Decode/render (client):** `AVSampleBufferDisplayLayer.sampleBufferRenderer`. No separate
  `VTDecompressionSession`, the renderer decodes in hardware internally. Build `CMSampleBuffer`s
  with `CMSampleBufferCreateReady` (`decodeTimeStamp = .invalid`, valid because reordering is
  off). Use `renderer.enqueue/flush/isReadyForMoreMediaData` (the *renderer's*, not the layer's).
- **Force a keyframe the moment a client connects**: never by tearing down the session.
- **The control-channel video fallback** (protocol v12): when video stops arriving for three
  seconds while the control channel still answers, the *client* asks the host to move video
  onto the control channel (`videoTransport`, 0x18), where it travels cut into 16 KB chunks
  (`videoChunk`, 0x17) so a control message is never stuck behind a whole keyframe. The host
  decides whether to honour it, it refuses when it has produced nothing lately, because a
  still screen and a blocked path look identical from its side, and caps the rate at the low
  tier while the picture is there. The lane it came from keeps being probed with keyframes
  every four seconds, and two of those arriving is what the client treats as recovery and asks
  to switch back on. Rules live in `apple/RemoteCore/VideoFallback.swift`, in values, so they can be
  tested without a network; the host's half is `VideoStreamer.use(transport:controlPeer:)`.

Reference for the directory layout: `apple/RemoteCore/Sources/RemoteCore/` holds `Framing`,
`Handshake`, `PairingSAS`, `TLSConfig`, `SelfSignedIdentity`, `PeerPinning`, `DeviceIdentity`,
`ClientSession`, `ClientTransport`, `RemoteCommand`, `InputTransform`, `InputEncoding`,
`CaptureSource`, `VideoWire`, `VideoFallback`, `ServiceDiscovery`, `ConstantTime`,
`ProtocolInfo`.

---

### The listening state machine (Mac host)

`HostListening` (`apple/PeeringKit/Sources/PeeringKit/Host/HostListening.swift`) is the one owner
of whether the Mac is listening: idle, starting, waiting, listening, stopping or failed, and who is
connected. It is pure. The host sends it inputs (Start, Stop, a server's event, the teardown
finished) and carries out the effects it returns in `apple/PeeringHost/HostModel+Listening.swift`,
the only place `server` is set or cleared. Each start takes a new generation, and an event from an
older server is dropped unless `HostEvent.outlivesItsServer` says it still matters. Tests:
`HostListeningTests` and `HostListeningLateEventTests` in `PeeringKitTests`, and
`HostEventOriginTests` in `apple/Tools/HostTests`.

### The session effect registry (Mac host)

`SessionEffect` and `SessionEffects` (`apple/PeeringKit/Sources/PeeringKit/Host/SessionEffects.swift`)
list everything the host turns on for the phones and has to take back: held input, privacy mode,
larger text, virtual displays, the sleep setting, the agent tools and more. The case order is the
undo order, and it is written nowhere else. The host calls `turnOn` where an effect starts and
`undoSessionEffects(for:)` (`apple/PeeringHost/HostModel+SessionEffects.swift`) when the last
client leaves, on Stop and at quit. That function's `switch` has no default, so a new effect does
not compile until it says how it is undone. An undo that fails leaves its effect on for the next
ending. A Stop and a quit first shut the server's input gate and release everything held down
(`SessionEffects.EndReason.endsInput`), whether or not held input is listed: a key pressed in the
closing seconds was otherwise posted after the release and never let go. Tests:
`SessionEffectsTests` and `SessionEffectsInputEndingTests` in `PeeringKitTests`.

### Analytics and Error Tracking

Both apps send anonymous counts and handled errors to PostHog (`Analytics.swift` in `apple/Peering/App/` and
`apple/PeeringHost/`), off with one Settings switch. Events carry `$process_person_profile: false`, so a
user is a device, not a person.

- **Errors carry no message.** `Analytics.failed(_:in:context:)` sends the domain and code, plus
  `error_type` and `error_case` from `ErrorDetail` (enum case name, never its payload, which can
  hold a path or an address). Anything extra goes in `context:` as a closed set of values.
- **`ErrorReportFilter` decides what is reported.** Network errors (offline, timeouts, dropped
  sockets, also as the cause under a wrapper such as Sparkle's) and ScreenCaptureKit's
  recoverable states (`-3801`, `-3821`) are dropped, and each other error is sent once per area per
  launch. 361 events from one offline retry loop is what made this necessary.
- **`connect_failed`** carries `reason` (a closed set, `ClientSession.FailureReason`), `after_ready`,
  `path`, `reconnect_attempt` and `seconds_into_session`. Builds before 202610064 sent no reason.
  Stage, error code, timings, network and route context are in `docs/analytics-events.md`, which
  lists every connection event with its closed value sets.
- **Event counts are mostly the developer's own devices** while there are few installs; read a rate
  only once real users arrive.

## 5. Traps: read this section twice

These are the ones that cost real time. Each was hit at least once.

### Environment / tooling traps

1. **zsh's `log` builtin shadows `/usr/bin/log`.** Writing `log show ...` silently invokes the
   zsh builtin and produces nothing useful, which looks exactly like "the app isn't logging".
   **Always write `/usr/bin/log`.**

2. **`security find-generic-password -w` triggers a modal keychain prompt and hangs forever.**
   Do not use it in an unattended script. It was hit once and had to be backgrounded and killed.

3. **zsh does NOT word-split unquoted parameter expansions.** `ID="--id probe-client-2";
   apple/Tools/run-probe.sh $ID` passes `--id probe-client-2` as **one argument**. Either inline the
   arguments or use an array (`ID=(--id probe-client-2); cmd "${ID[@]}"`).

4. **A bare `swift build` breaks the probe.** SwiftPM's default ad-hoc signature is derived
   from the build hash, so rebuilding without signing changes the probe's code identity →
   keychain ACL mismatch → `errSecAuthFailed`. Always go through `apple/Tools/run-probe.sh`.
   *(This trap was hit a second time by the agent that wrote this file, which had recorded it
   in memory and still violated it. Go through the script.)*

5. **The repository folder and its all-lowercase spelling are the
   same directory** (inode 256522752), case-insensitive filesystem, not a duplicate. Both are
   registered as working directories; don't be confused by tooling that reports both.

6. **There is a stray `./build/` at the repo root** holding a second DerivedData
   (`Index.noindex`, `SourcePackages`) from an earlier `-derivedDataPath ./build` run. It is
   gitignored. Harmless, but it can make "which build is current" confusing.

7. **Building steals focus, so injected keys miss.** A build that brings Xcode to the front
   means synthetic keystrokes land in Xcode, not the intended target. Sequence probe runs so
   nothing rebuilds mid-injection.

### Swift / Xcode traps

- **iOS floats Picture in Picture on its own** even with
  `canStartPictureInPictureAutomaticallyFromInline` false and the app's own start declined. With the
  setting off, `SessionPiP` keeps no controller at all.
- **The session picture is placed by a layer transform**, so `withAnimation` on `pan` or `zoom`
  jumps. Animate by stepping the value (`SessionSurface+PanSettle.swift`).

8. **SourceKit diagnostics are not compiler errors.** After a Clean, `.swiftmodule`s are
   deleted, `RemoteCore` becomes unresolvable, and *every* file importing it cascades into
   unrelated-looking errors (`Cannot find type 'ClientSession' in scope`, `Cannot call value of
   non-function type 'Binding<Subject>'`, …). This looks catastrophic and is not. Decisive
   check: look at Xcode's own `*.xcactivitylog` in
   `~/Library/Developer/Xcode/DerivedData/Peering-*/Logs/Build/`, a "Build succeeded" next to
   a "Clean succeeded" means you are chasing ghosts. Rebuild to repopulate.

9. **Swift 6: a C callback's closure infers `MainActor` isolation and SIGTRAPs.** Needs explicit
   `@Sendable`. (See also trap #11 for the ScreenCaptureKit variant.)

10. **`CGDisplayPixelsWide` returns POINTS, not pixels.** It reports 1512×982 on a Retina
    panel, not 3024×1964. A wrong pair here *cancels out* in coordinate maths, so it hides.

11. **SCK frame info is sample-level.** `CMGetAttachment` returns nil for it. Reading it wrong
    looks *exactly* like denied Screen Recording permission, a silent black stream. This is
    the single worst failure mode in the app.

12. **`CGEvent` flags bit 29 is always set.** Raw `flagsState` is never zero, so compare through
    a modifier mask, never against zero.

13. **`CGEvent(mouseEventSource:)` does not exist**, the label is `source:`. The original spec
    sample had three calls that do not compile.

14. **`SCDisplay.width`/`height` are in points, not pixels.** Use `CGDisplayPixelsWide(_:)` or
    `SCContentFilter.pointPixelScale`.

15. **`sourceRect` is in points while `destinationRect` is in pixels**, an easy off-by-scale bug.

16. **`SCContentFilter.backgroundColor` defaults to clear, not black.** App and window capture
    must set it explicitly or the client shows a transparent-onto-garbage surface.

17. **`CGPreflightScreenCaptureAccess()` only checks, it never prompts.** Using it as a gate
    creates a deadlock where the app never asks and therefore never receives permission. Call
    `CGRequestScreenCaptureAccess()` to prompt.

18. **`NSScreenCaptureUsageDescription` does not exist** and is inert. Adding it is cargo cult.
    The prompt uses a system string that cannot be customised.

19. **`INFOPLIST_KEY_NSBonjourServices` is silently inert.** It must go in the real Info.plist
    (`apple/Config/Peering-Info.plist`), even though `INFOPLIST_KEY_NSLocalNetworkUsageDescription`
    and friends work fine as build settings. Missing Bonjour services makes browse fail
    *quietly*, no prompt, no error.

20. **Sign stably.** Ad-hoc or per-build signing changes app identity, so TCC treats every build
    as a new app and re-prompts, the usual cause of "it asks for permission on every run".
    After granting Screen Recording, a **full quit-and-relaunch** is usually needed because
    consent is evaluated at process start.

21. **There is no multi-display `SCContentFilter`.** Every initializer takes a single `SCDisplay`.
    The plural `includedDisplays`/`includedApplications`/`includedWindows` are read-only
    introspection (macOS 15.2+), not construction inputs. One stream at a time is the natural
    model, not a compromise.

22. **Dropped frames are not reported by ScreenCaptureKit.** There is no "dropped" `SCFrameStatus`;
    `.idle` means *the display did not change*, which is not loss. Real drops show up as
    `VTEncodeInfoFlags.frameDropped` on the encode callback. Don't conflate the two.

23. **`NSEvent.ModifierFlags` and `CGKeyCode` are absent from the iOS SDK.** (Bit *values* line
    up with `kCGEventFlagMask*`, shift `1<<17`, control `1<<18`, option `1<<19`, command
    `1<<20`, but they are an AppKit bit layout and must not live in shared code.)

### Testing-methodology traps

- **Session-level tests catch what policy tests cannot.** `ClientStallTests` drives a real
  `ClientSession` against the scripted QUIC Mac and found `startVideoWatch()` clearing `readyAt`, the
  silence watchdog's only baseline before the first pong: a Mac that never answered left the session
  connected for ever. New connection behaviour gets a test of this kind, not only a unit test of its rule.

24. **A deterministic failure is a mapping problem, not noise.** When `--drive` failed with all
    four moves 20–54pt off, **byte-identical across runs**, the byte-identical part was the
    signal: timing jitter cannot produce identical offsets. Fit `actual = a·expected + b` per
    axis from the sample points and you get the exact wrong rectangle in one step. A *scale*
    error and a *rect* error are indistinguishable until you do this fit.

25. **A `settle`'s pong proves only that the command was received, not that its effect landed.**
    The host applies a source switch in a **detached `Task`**, so waiting for an async host
    effect requires polling its observable consequence.

26. **Probe checks must *establish* host state, not assume it.** Two checks failed
    deterministically with the host behaving perfectly, because each silently assumed a state
    an earlier check had changed:
    - `--drive` computed expectations from `CGDisplayBounds` (the display) while the host maps
      input through *whatever it is currently capturing*, and it deliberately keeps capturing
      the last client's source after that client leaves. `input.transform` starts correct
      (`HostModel.swift:113`) and is only reset by `ensureCapturing()`, which runs **only on a
      video connection**, and `--drive` is control-only. Now self-correcting: it asks for the
      main display and polls until the mapping actually changes.
    - The switch check needs the **catalogue**'s declared `pixelSize` to know how many
      `videoConfig` updates the host owes (two sources compositing to the same size owe none).
      The catalogue is pushed unsolicited ~3 ms after connect and can land *after* the probe's
      last control-channel read; a `--video-recv` run reads only the video channel for the whole
      window, so it can miss it and fall back to guessing. Now it awaits the catalogue first.

    **Both were test defects, not product defects.** When a check fails, the first question is
    "what did this check assume?"

27. **The catalogue is pushed unsolicited and is not guaranteed to beat the pong.** See above.

28. **A quiet screen hides capture races.** Seven attaches with a static screen gave
    `0 discarded awaiting a keyframe` every time; four attaches with the screen actively
    changing gave 1, 2, 2, 3. Use `apple/Tools/activity.sh`.

29. **Keychain ACL denial is indistinguishable from "no key".** `loadOrCreateKey`
    (`SelfSignedIdentity.swift:187-222`) mints a **second** key when `SecItemCopyMatching`
    fails: application tags are not a uniqueness constraint for keys, so
    `SecKeyCreateRandomKey` with the same tag succeeds. The probe then presents a new public
    key and the host refuses with *"a client claiming to be X presented a different key"*,
    which reads like an attack, not like a local signing problem. The fix is
    `--reset --id <new-id> --accept`.

30. **The secrets moved to the data protection keychain.** `apple/RemoteCore/SecretStore.swift` is the
    one place that says which keychain an item belongs to, and every `SecItem*` call plus
    `SecKeyCreateRandomKey` in this repository goes through it. It was the login keychain, whose
    items carry an access control list naming the *certificate* they were created under, so signing
    the same app with a different certificate made every item a stranger: macOS asked for the
    keychain password once per item, on every launch, and `Always Allow` was the only cure and only
    one item at a time. An item in the data protection keychain belongs to an access *group*
    instead, the group is the app's `application-identifier`, and that comes from the team rather
    than from the certificate. Development and Developer ID builds of this app are signed by
    different certificates and carry the same identifier, so the prompts are gone and stay gone.

    Two things to know before touching it. It is a **different keychain**, so nothing already
    stored moves: the host mints a new identity on the first launch and every paired phone pairs
    again, once. And the function **asks whether the process is entitled** rather than assuming,
    because `apple/Tools/PeeringProbe` is this same code linked into a SwiftPM executable that is signed
    with no entitlements at all. A process that cannot claim a group gets the login keychain, which
    is where the probe has always been and what its pinned signing identity is arranged around. If
    a future binary of ours mysteriously cannot see its own items, check which branch it took
    before checking anything else.

---

## 6. Current status (as of 2026-09-14)

### Working and verified

All of the following was green in the regression sweep:

| Check | Result |
|---|---|
| `--drive` | `cursor control verified` |
| `--hold-drop 55` | `HOLD AND DROP OK` |
| `--hold-button-drop 0` | `BUTTON HOLD AND DROP OK` |
| Input actions (keycode, cmd-combo, space switch, Unicode text) | all sent, no stuck modifiers |
| 3-source switch | `2 config update(s) (2 owed)` |
| Video accept / refusal | ✓ / ✓ |
| `--catalog` | `CATALOGUE OK · 38 source(s) offered` |
| Source lifecycle | A left on `window:24454` 600×500 → B got `1512×982` display |
| Keyframe gate under motion | counters 4→8 across 6 attaches, `dropped 0` |
| `RemoteCore` tests | **100 tests in 14 suites pass** |
| iOS device build | `BUILD SUCCEEDED` |

### End-to-end on hardware: **it works**

Verified on a real iPhone 15 Pro Max on 2026-09-14:

```
08:42:16  iPhone connected · TLS 1.3 · 65-byte key
08:42:16  Pairing code for iPhone: 057369
08:42:21  Paired with iPhone                      <- user confirmed the SAS match
08:42:22  encoder ready · ... 1800×1168 @ 60 fps 7 Mbps
08:42:22  video client attached · 1800×1168 h264
08:42:42  video client detached · sent 439, 11 keyframe(s), dropped 2
```

**20 seconds of live video, 439 frames, on the phone.** The whole vertical slice works.

### Open issue: reconnect loop (under investigation)

Immediately after that 20-second session ended, the iPhone entered an endless
connect→disconnect loop:

```
08:42:42.478  iPhone disconnected
08:42:43.534  iPhone connected · TLS 1.3 · 65-byte key
08:42:43.627  iPhone disconnected          <- ~90ms
08:42:45.933  iPhone connected
08:42:45.945  iPhone disconnected          <- ~12ms
...continues indefinitely, every 0.6–3s...
```

TLS succeeds every time and the host logs the client as connected, then it dies within
10–100 ms. The iOS app stays in the foreground and keeps retrying. **This is the current
front-burner bug**, a diagnosis was in flight when this file was written; check the repo's
recent commits/notes for the outcome before re-investigating from scratch.

---

## 7. Product behaviours worth knowing before "fixing" them

- **`forgetChosenSourceIfIdle()`** (`VideoCoordinator.swift:180`) exists so the next client does
  not inherit a departed client's source choice. Clearing the *choice* is synchronous and
  needs no ordering; it deliberately does **not** stop the capture stream, because a stop
  landing second can black out a client that has already arrived.
- **`ensureCapturing()`** (`VideoCoordinator.swift:259`) is deliberately **not** "is anything
  being captured", a stream left running on a departed client's source is still running, and
  answering the narrow question is what let it be shown to the next client.
- **Switching sources rebuilds the `SCStream`** rather than calling `updateContentFilter(_:)`.
  That is a deliberate trade: an in-place swap still owes a fresh keyframe and still leaves the
  encoder holding a surface of the old size, so it saves the stream setup and nothing else while
  adding a second code path whose failure mode is frames in the wrong shape. The client sees no
  reconnect either way.
- **The catalogue suppression lives per-`HostSession`, not host-wide.** A host-wide "last
  catalogue" could not tell *which* client already had it, so the first client suppressed the
  push for all the others and every later client got an empty source picker.
- **The capture watchdog covers the start window only.** A static screen also produces no
  frames, but a static screen still delivers its *first* frame, so "no frame has **ever**
  arrived" distinguishes a dead stream from a still one, and later silence is left alone.
- **Video frames are droppable; keyframes are not.** `mouseDown`/`mouseUp`/`keyDown`/`keyUp` are
  never coalesced or reordered, a dropped `mouseUp` leaves a stuck button.
  `mouseMove`/`joystickMove` are coalesced to ~60 Hz (iOS emits up to 120 Hz).
- **`--video-only` is expected to be refused**: a video connection with no authorized control
  session must be rejected.
- **Clicking a captured app/window cannot defeat window stacking.** If the app is behind
  another window the injected click lands on whatever is actually frontmost. The mitigation is
  to raise the app on selection, not to synthesize around it.
- **`coordinator.onGeometry` is wired but nothing consumes it**: input mapping from the
  frame's content rect is deliberately deferred. This is where subtle drift bugs will live.

---

## 8. Working agreements

- The user's standing instruction is **"continue all work until you are done and i can verify"**
  carry work through to a verifiable state rather than stopping to check in at each step.
- The user has authorised **spawning subagents to parallelise** work.
- **Keep explanations plain and short.** Direct feedback: *"i dont understand what did you just
  wrote."* No jargon dumps, no long recaps. Say what happened and what to do next.

---

## Widgets, watch and routines

- **A widget is its own process.** It cannot ask the app anything, so the app writes plain values into
  `SharedStore` (`apple/Shared/SessionActivityAttributes.swift`, App Group) and reloads the timeline by kind.
  A new shared type goes in that file, which both targets already compile; a new file in `Shared/` needs
  target membership added by hand. Widgets use state blue (`WidgetTint.state`) and white opacities only.
- **Widget kinds:** `PeeringQuickConnect`, `PeeringAgents`, `PeeringApprovals`, `PeeringRoutines`,
  `PeeringMacStatus`. Approval text on the Lock Screen is `.privacySensitive()`.
- **Routines.** `AgentRoutine.notifiesWhenDone` is optional so a routine saved by an older build decodes;
  nil means notify. The host sets `AgentSession.finishAlert` on a routine's chat: true pushes the result
  whatever the phone's presence, false never does, nil leaves it to the phone's alert settings. It is not
  persisted, so a chat resumed after a Mac restart falls back to those settings.
- **Watch.** `PeeringWatch` is approvals only. The phone's list is authoritative while the phone is
  reachable; notification-sourced items it no longer lists are dropped. There is no complication yet.

---

## QUIC transport

Design, stages and what gets deleted: `docs/quic-transport.md`. It replaces the hand-built streams
(`Streams/`, `docs/lane-streams.md`), which stay only until stage 6 removes them. What is not
obvious from the code:

- **Library.** quiche (Cloudflare), sans-IO, through a small Rust crate in `apple/Quic` that adds
  one C function, `peering_quic_config_new`, building the TLS context from the keychain's DER
  certificate and X9.63 P-256 key. `apple/Quic/build-xcframework.sh` builds
  `RemoteCore/Binaries/PeeringQuic.xcframework` (iPhone, Simulator, Mac universal), which is
  gitignored: run the script on a fresh checkout before building the apps.
- **Never call `verify_peer` on the config.** quiche implements it by resetting the TLS verify mode
  with no callback, which silently stops the Mac asking for the phone's certificate. Each end checks
  the other's key against its pin after the handshake (`QuicSession.peerPublicKey`).
- **Unidirectional streams must be allowed explicitly** (`initial_max_streams_uni`). At quiche's
  default of zero every stream frame is dropped without an error; datagrams still work, which makes
  it look like a framing bug.
- **A stream's priority can only be set after its first write**: quiche refuses one for a stream
  that does not exist yet.
- **quiche takes new stream data only up to the congestion window.** Bytes it refuses wait in
  `QuicSession.unsent` and are retried most urgent stream first; retried in dictionary order, a
  file transfer took the room and held a command back for the whole transfer.
- **Moving paths needs spare connection ids** on both ends (`issueSpareConnectionIDs`, done once
  the handshake completes); without them `probe_path` fails with `OutOfIdentifiers`.
- **Relay.** QUIC packets ride the relay's existing UDP forwarding: each end puts its 16-byte video
  token in front of every packet it sends to the relay (`QuicEndpoint.RelayRoute`) and the relay
  strips it. The Mac sends the bare token first so the relay knows where it is. The relay's session
  liveness and relay-time metering used to come only from the TCP control splice, which QUIC
  sessions never open; see the relay change in `relay/` for how UDP traffic now counts.
- **Moving a LAN session onto the relay** (`ClientSession+CarryOver.swift`, rules in
  `CarryOverPolicy`). Silence starts it, without waiting for iOS to report the Wi-Fi gone: no
  picture or path pong for 1.5 s, and pings unanswered for one second plus four round trips of the
  path, never under 1.5 s and never over 4 s. The LAN's fixed 1.5 s, applied to a tailnet path on
  cellular, carried a session away 1.5 s after it connected. A path that delivers no packet at all
  in that time is gone and is left at once. One whose packets still arrive is slow: it is kept for
  the first 5 s after the session is ready (the Mac is starting its capture and the path has
  measured nothing, so late answers say little) and after that until pings have gone unanswered
  for the full 4 s. A liveness check that comes back silent during a move waits one more window
  (6 s, `moveWindow`) instead of failing. A relay allocation is asked for on any network change and
  held unbound: the relay meters a route only once both ends are bound to it, so a route kept warm
  for the whole LAN session would spend the free plan's minutes.
- **The Mac has to answer a move** (`CarryOverPolicy.MoveWatch`) when it is a carry-over onto the
  relay or a move off the relay onto a direct path, or the session redials: a control channel a
  move left stuck has only ever been cured that way. The wait for the first reply is one second
  plus two round trips of the new path, never under 1.2 s on the relay or 2 s on a direct path
  (the first ping can be lost in the switch) and never over 4 s; packets still arriving at the
  end of it are a path that answers late, so the wait runs on to the 4 s. The wait follows the
  connection: a second move before the reply restarts it on the new path, by that path's figure.
  Judged by the relay's 1.2 s after the connection had already moved on to a direct path, it ended
  a working session. What the mover may move onto next is under Direct path in
  `docs/quic-transport.md`.
- **quiche alternates packets between datagrams and stream data** (`emit_dgram` in `send_single`),
  so pictures cannot starve the control stream inside quiche. Pongs still arrive late behind a
  keyframe burst; the silence watchdog therefore counts arriving pictures as a live link.
- **One keyframe on the wire at a time** (`KeyframeFlight`). Each delta dropped behind a keyframe on
  a cold connection used to ask for another: ten in 1.5 s. The first picture is also capped at
  1.5 Mbit/s until the rate governor's first reading.
- **Debug probe.** Developer › QUIC test on the phone measures handshake, round trips and datagram
  throughput against a Mac echo server on UDP 51517, which starts only after
  `defaults write pl.dmq.peering.host quicSpike -bool YES` (the installed host is a Release build).

## QUIC on Windows and Android

Plan, status and what was not run: `docs/plans/quic-android-windows.md`. The shared Rust core is `windows/crates/peering-quic`
(sans-IO, tested over an in-memory pair); the host's UDP side is `peering-net/src/quic`; Android reaches the same crate through
`android/quic` (JNI) and `android/core/quic`. What is not obvious from the code:

- **A port that copied an old layout fails silently.** The parity chunk gained a `group` byte after the Rust and Kotlin ports
  were written, and `setParityGroup` and `setAudioEnabled` (protocol 21) were never added to the Rust `RemoteCommand`. The first
  would have mis-rebuilt every picture from a current peer and the second ends a Windows session, because an unknown command
  case closes it by design. When iOS adds a wire field, add it to `windows/crates/peering-wire` and `android/core/wire` in the
  same change.
- **Tokio's `try_send_to` drops the first datagram on a socket nobody has polled.** It only tries once the reactor has seen the
  socket writable, so a new relay port lost its bare-token bind and the relay never learned where the host was. The driver sends
  through a plain non-blocking socket and uses tokio only to read.
- **Connection ids are a finite pool per connection.** Each move of a phone uses one; the peer retiring the old one is what frees
  room, and quiche hands a retired id's path a fresh one, so retiring from the app wastes it. Top up spares on every activity,
  not once. A phone gets as many moves as ids the host may issue (7 between Android and Windows, 3 with an iPhone declaring 4),
  then must reconnect.
- **The Android Keystore key cannot be read, so BoringSSL cannot be given it.** The JNI library calls back into Kotlin to sign
  the handshake (`PrivateKeyMethod`). A signer that throws or returns null fails the handshake and nothing else. R8 must keep
  `QuicNative` and `KeystoreSigner.sign` by name or every handshake fails with no error (`app/proguard-rules.pro`).
- **The Windows host now needs CMake and NASM to build** (BoringSSL). Unverified on a Windows machine. The firewall gained a UDP
  rule and its marker revision was bumped so an existing install is asked to replace its rules.
- **Android falls back to TLS on TCP** when QUIC does not answer, so it still reaches a host that has no QUIC. Remove that, and
  the Windows TLS listener, only after a run against real devices.
- **A test of "nothing was sent" needs a barrier.** The host's quiet state after a pairing offer is one; a `|| true` in a wait is
  not.

## 9. Reference

- Bundle ids: `pl.dmq.peering` (iOS), `pl.dmq.peering.host` (Mac). Keychain pin services are
  `pl.dmq.peering.client.pins` (client) and `pl.dmq.peering.pins` (host). The repo, the targets
  and the schemes are all named Peering.
- Port: **51515**
