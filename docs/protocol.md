# Peering wire protocol, version 21

This is the contract between a Peering client (phone), a Peering host (computer) and the relay. The
Swift code in `apple/RemoteCore` is the reference implementation; where this document and that code
disagree, the code wins and this file has a bug. Companion files: [protocol/video.md](protocol/video.md),
[protocol/relay.md](protocol/relay.md), [protocol/keymap.md](protocol/keymap.md), test vectors in
[protocol/vectors/](protocol/vectors/README.md).

Words: MUST and MUST NOT are used in the RFC sense. UNVERIFIED marks a shape inferred from how Swift's
synthesized `Codable` behaves and not yet confirmed by a test or a captured message.

## 1. Compatibility rules

* `protocolVersion` in both hellos MUST equal 21 (`ProtocolInfo.swift`, `Vectors.kt`, `handshake.rs`). Exact equality is enforced by both
  sides (`ClientSession+Handshake.swift:38`, `HostSession+Handshake.swift:71`). Do not bump it for an addition.
* Version 21 removed every `supports...` capability flag from the hellos: with exact equality, both ends always speak the same
  commands. A new command, kind or field since then follows the next point, not a bump. The only host facts left in the hello are real
  differences between hosts: `supportsVirtualDisplayManagement`, `pushesTerminalAlertsWhileConnected`, `agentChatAgents`,
  `hostPlatform`.
* Unknown JSON object keys are ignored. A peer that sets the optional `skipsUnknownMessages` in its hello (the iPhone app
  and the Mac host, `Handshake.swift:49-51`, `ServerHello.swift:56-58`) also steps over what it has no name for and keeps
  the session: a frame of an unknown kind is skipped (section 3), and so is a message whose case, or whose required enum
  value, it does not know. An unknown enum value costs an optional field its value and a list that element, and an enum
  with a case for "something else" reads as that case (`Wire/UnknownWireValue.swift`, `Wire/MessageCodec+Tolerance.swift`).
  A malformed payload is still an error: the Mac ends the session on one (`HostSession+Sending.swift:36-46`).
* A peer whose hello lacks the flag ends the session on an unknown kind or case: a build of any of the four apps from
  before the field. The Android app and the Windows host skip the same way now (`Framing.kt` `nextKnown`, `framing.rs`
  `next_known_frame`, `tolerance.rs`) and send the flag; their older builds fail on an unknown kind. So a new command,
  request, event or kind goes unguarded only to a peer that set the flag (`ClientSession.peerSkipsUnknownMessages`, and the
  same fact on the Mac's `HostSession`), and keeps a capability flag of its own when the sender needs it carried out.
* A receiver MUST drop a control payload larger than 64 KiB (`maxControlPayload`, `ProtocolInfo.swift:32`) and a
  frame larger than 16 MiB. Senders are not stopped from exceeding the 64 KiB figure, so they MUST chunk. The 64 KiB
  figure is enforced before the session is ready (hello and pairing frames). After that, a shipped Mac host sends larger
  control messages (the source catalogue with thumbnails, terminal output), so a receiver accepts anything up to 16 MiB
  once the handshake is done, as the iPhone and Android do.

## 2. Transport

* Host listens on TCP port 51515 (`ProtocolInfo.swift:41`). Every socket on both sides MUST set `TCP_NODELAY`.
* TLS 1.3 only, in both directions (`TLSConfig.swift:41,63`). The client is always the TLS client and the host is
  always the TLS server, including when the host dialled out to the relay.
* Mutual authentication with self-signed P-256 certificates (section 4). The TLS layer accepts any certificate. Trust is
  decided afterwards by comparing the peer's public key with a stored pin.
* No ALPN is set. Cipher suites are the TLS 1.3 defaults of the platform.

Discovery on the LAN: DNS-SD service `_remotedesktop._tcp` on port 51515 with TXT keys `id` (device id, required),
`name` (display name), `v` (protocol version as decimal) (`ProtocolInfo.swift:39-47`). The type is shared with Apple's
Screen Sharing, so a browser MUST ignore entries without `id`. The advertisement is a hint only; nothing security
relevant is decided from it.

### 2.1 Connections

* LAN: two TCP connections to the host. The first frame on each, after TLS, is `connectionRole` (kind 0x01) with a
  one byte payload: 1 control, 2 video (`Framing.swift:197-200`). The control connection then handshakes. The video
  connection has no handshake; the host MUST refuse it unless an authenticated control session exists for the same
  client public key (`HostSession+Handshake.swift:51-61`, AGENTS.md "video-only is expected to be refused").
* Relayed: one connection only. After the relay splice, the client sends `connectionRole` 1 and handshakes as usual.
  There is no second TCP connection; video travels on the UDP lane with the control stream as fallback
  (`ClientSession.swift:429-430`, [video.md](protocol/video.md)).

## 3. Framing

```
u32 length (big endian)   counts the kind byte plus the payload; MUST be >= 1 and <= 16 MiB
u8  kind
payload (length - 1 bytes)
```

(`Framing.swift:143-240`.) A decoder MUST check the length before buffering and MUST accept frames split across reads
or coalesced in one read. The Apple decoder steps over a whole frame of an unknown kind and reads on, with the length
limits still applied to it (`FrameDecoder.nextKnown(skipped:)` and `drainKnown(skipped:)`, `Framing.swift:180-196`).
The Android and Windows decoders step over it the same way; their builds from before the flag fail on one, which closes the connection.

| Kind | Name | Direction | Payload |
|---|---|---|---|
| 0x01 | connectionRole | C to H | 1 byte, 1 control or 2 video |
| 0x02 | clientHello | C to H | JSON `ClientHello` |
| 0x03 | serverHello | H to C | JSON `ServerHello` |
| 0x04 | pairConfirm | C to H | JSON `PairConfirm` |
| 0x05 | pairResult | H to C | JSON `PairResult` |
| 0x06 | command | C to H | JSON `RemoteCommand` |
| 0x07 | catalog | H to C | JSON `CaptureCatalog` |
| 0x08 | setCaptureSource | none | declared in the enum but never routed by the host; use the `setCaptureSource` command |
| 0x09 | videoConfig | H to C | JSON `VideoStreamConfig` |
| 0x0A | videoFrame | H to C | binary, see video.md |
| 0x0B | ping | C to H | JSON `PingPayload` (may be empty from old clients) |
| 0x0C | pong | H to C | echoes the ping payload |
| 0x0D | error | H to C | JSON `ErrorPayload` |
| 0x0E | pairCommit | both | JSON `PairingCommit` |
| 0x0F | pairReveal | both | JSON `PairingReveal` |
| 0x10 | notice | H to C | JSON `NoticePayload` |
| 0x11 | clipboardContent | H to C | JSON `ClipboardPayload`; `concealed: true` when the app it was copied from marked it as secret: offer it for pasting, never show or store it |
| 0x13 | audioConfig | H to C | JSON `AudioStreamConfig` |
| 0x14 | audioFrame | H to C | binary, see video.md |
| 0x15 | terminalRequest | C to H | JSON `TerminalRequest` |
| 0x16 | terminalEvent | H to C | JSON `TerminalEvent` |
| 0x17 | videoChunk | both lanes | binary chunk, see video.md |
| 0x18 | videoTransport | C to H | JSON `VideoTransportRequest` |
| 0x19 | videoKeyRequest | C to H | empty |
| 0x1A | videoKey | H to C | JSON `VideoKeyGrant` |
| 0x1B | directProbe | both, UDP only | empty, sealed |
| 0x1C | textFocus | H to C | JSON |
| 0x1D | fieldState | H to C | JSON |
| 0x1E | agentRequest | C to H | JSON `AgentRequest` |
| 0x1F | agentEvent | H to C | JSON `AgentEvent` |
| 0x20 | previewRequest | C to H | JSON `PreviewProxyCommand` |
| 0x21 | previewEvent | H to C | JSON `PreviewProxyEvent` |
| 0x22 | pointerReport | H to C | JSON `NormalizedPoint` |
| 0x23 | clientState | C to H | JSON `{"background": bool}` |
| 0x24 | activityToken | C to H | JSON `ActivityTokenPayload` |

(0x12 is unused.) A host that does not implement a kind it was never sent need not decode it. A host that receives
a kind it does not implement MUST ignore it rather than close, unless it is malformed.

## 4. Identity and pinning

* Each device has one long-term P-256 key. The host and the client use separate keys (Apple tags
  `pl.dmq.peering.host.identity` and `pl.dmq.peering.client.identity`, `SelfSignedIdentity.swift:19-20`).
* Each launch the device mints a fresh self-signed certificate over that key: version 3, ECDSA with SHA-256,
  subject and issuer `CN=<device name>, O=Peering`, `notBefore = now - 1 h`, `notAfter = now + 3650 days`,
  extensions BasicConstraints (critical, not a CA), KeyUsage digitalSignature, ExtendedKeyUsage serverAuth (host) or
  clientAuth (client) (`SelfSignedIdentity.swift:215-241`). Peers pin the key, not the certificate.
* The pin value is the 65 byte uncompressed point `0x04 || X || Y` (`SelfSignedIdentity.swift:37`). The Swift names
  it SPKI but it is not the DER SubjectPublicKeyInfo. UNVERIFIED: the host side obtains the same 65 bytes from
  `subjectPublicKeyInfoBytes` (`SelfSignedIdentity.swift:150`); implementers MUST compare against the point extracted
  from the certificate they actually received.
* The client takes the host key from the TLS certificate it received and never from a message. The host takes the
  client key from the client certificate. Comparisons MUST be constant time.
* A pin store maps a peer device id to its 65 byte key. The device id is a UUID string (uppercase, hyphenated).
* First pairing: the client TLS verifier accepts any server certificate and records the key; nothing is trusted until
  pairing succeeds (`TLSConfig.swift:87-91`). Afterwards a pinned host whose key differs MUST fail the connection.

## 5. Handshake

On the control connection, after `connectionRole`:

1. C sends `clientHello`.
2. H validates: version equal (else closes), `clientID` and `clientName` at most 256 UTF-8 bytes, client key present.
   If the id is pinned to a different key, H closes (`clientKeyMismatch`).
3. H sends `serverHello` with `alreadyPaired = (clientKeyIsPinned && lostPairing != true)`
   (`ClientHello.hostTreatsAsPaired`, `Handshake.swift:37`). `macAddresses` is included only when `alreadyPaired`.
   If `alreadyPaired` and `resumeSource` is present, H switches to that source.
4. C validates: version equal; if it dialled a specific host id, `serverID` MUST equal it; if it holds a pin for
   `serverID` the key MUST match; if it holds no pin and `alreadyPaired` is true it MUST refuse (the host's claim
   proves nothing) (`ClientSession+Handshake.swift:29-76`).
5. If `alreadyPaired`: both sides are ready. Otherwise section 6.

Ready state: C pings every 1 s (`ClientSession+Liveness.swift:5`) and H answers with `pong` echoing the payload.
H pushes `catalog` unsolicited shortly after ready; it can arrive after the first pong. C sends its quality tier
(`setStreamQuality`) as soon as it is ready. H checks every 5 s and ends an authorised session silent for more than 60 s, an unauthenticated one silent for
more than 30 s, and a pairing awaiting approval silent for more than 120 s (`HostServer.swift:310-319`). Any frame
counts as liveness.

## 6. Pairing (short authentication string)

Both screens show six digits derived from the handshake; the user confirms they match. Domain strings and layout:

```
commitment(eph, nonce) = SHA256("MacCast-Pairing-commit-v1" || eph || nonce)      eph = 65 byte P-256 x9.63 point, nonce = 32 random bytes
```

Order (each side commits before it sees the other's reveal, `PairingSAS.swift:9-18`):

1. C to H `pairCommit{commitment}`
2. H to C `pairCommit{commitment}`
3. C to H `pairReveal{ephemeralPublicKey, nonce}`
4. H to C `pairReveal{ephemeralPublicKey, nonce}`

Each side verifies the other's reveal against its commitment (constant time) and then builds the transcript
(`PairingSAS.swift:112-134`): the concatenation of the following fields, each as `u32 big-endian length || bytes`:

1. UTF-8 `"MacCast-Pairing-SAS-v1"`
2. protocolVersion as `u16` big endian (2 bytes)
3. clientID UTF-8
4. serverID UTF-8
5. client ephemeral public key
6. server ephemeral public key
7. client nonce
8. server nonce
9. server identity public key (the 65 byte point from the TLS certificate)

Code = first four bytes of `SHA256(transcript)` as a big-endian `u32`, modulo 1,000,000, formatted as six digits with
leading zeros (`PairingSAS.swift:65-78`). Frozen check: protocol version 1, client id `iphone-15-pro-max`, server id
`mac-studio-01`, client ephemeral 65 x 0xA1, server ephemeral 65 x 0xB2, client nonce 32 x 0xC3, server nonce 32 x 0xD4,
server identity 65 x 0xE5 yields `365357` (`PairingSASTests.swift:56`). No key agreement is performed; the ephemeral
keys only feed the transcript, so a new P-256 key per pairing is the safe way to produce them.

5. H displays the code and a QR code, then waits.
6. C shows the code, the user confirms, C sends `pairConfirm{accepted, proof?}`. If the user rejects, `accepted=false`.
7. If `proof` is present, H verifies `proof == HMAC-SHA256(key = secret, message = "MacCast-Pairing-proof-v1" || transcript)`
   with `secret` the 16 random bytes it put in the QR (`PairingSAS.swift:51-63`, `HostSession+Handshake.swift:233,258`). A
   valid proof means the client saw the host screen, so H pairs without asking. No proof: H asks its own user to approve.
8. H pins the client key, then sends `pairResult{accepted, reason?}`. C pins the host key only after `accepted`. A side
   whose store write fails MUST report failure, not success.

Pairing QR payloads (`PairingPayload.swift`):

* Host identity link: `https://getpeering.app/mac?id=<UUID uppercase>` (the scanner also accepts a bare UUID).
* Code link: `peering://pair?code=NNNNNN&secret=<lowercase hex>`; six digits alone are also accepted when typed.
  The two parsers refuse each other's payload.

## 7. JSON encoding rules

Control payloads are the output of Swift's `JSONEncoder` with default settings (relay signalling is the exception,
see relay.md). Reproduce these rules exactly:

* Struct: object with property names as keys. An optional that is nil is an absent key, never `null`. Decoders MUST
  accept both absent and `null`.
* Enum without associated values and a string raw value: the raw string (`"h264"`, `"left"`).
* Enum with an integer raw value: the integer (`MouseButton`: left 0, right 1, middle 2).
* Enum with associated values: an object with one key, the case name, whose value is an object of the labelled values
  (`{"mouseMove":{"to":{"x":0.5,"y":0.25}}}`). An unlabelled value is keyed `_0`
  (`{"setVideoEnabled":{"_0":false}}`, confirmed by `ProtocolModelTests.swift:341`). A case with no values is an
  empty object (`{"lockScreen":{}}`, UNVERIFIED).
* `Data`: standard base64 with padding. `UUID`: uppercase hyphenated string. `Date`: a number of seconds since
  2001-01-01T00:00:00Z (no date strategy is configured anywhere in the repository).
* `Double`/`Int`: JSON numbers. `UInt16`/`UInt32`/`UInt64` values are plain integers.
* `CGSize`: an array `[width, height]` (UNVERIFIED).
* Dictionaries with string keys are objects.
* `Modifiers` is a bare integer (`RemoteCommand.swift:21-31`).

`ClientHello`: `clientID`, `clientName`, `protocolVersion`, `wantsPairing`, and optional `resumeSource` (a `CaptureSource`), `lostPairing`,
`skipsUnknownMessages`.

`ServerHello`: `serverID`, `hostName`, `protocolVersion`, `alreadyPaired`, and optional `macAddresses` (array of strings),
`supportsVirtualDisplayManagement`, `pushesTerminalAlertsWhileConnected`, `agentChatAgents` (array of strings), `skipsUnknownMessages`.

Additive fields, read by the Mac host from the build after the shipped one (older builds ignore them): `ClientHello.clientPlatform`,
`ClientHello.videoCodecs` (ordered array of `"h264"`/`"hevc"`, best first), `ServerHello.hostPlatform` (`"macos"` from the Mac host).
`ClientHello.sessionRef` (optional string, 8 lowercase hex characters, random per connection attempt and kept across automatic resumes) is an analytics tag only: the Mac copies it onto its own events when it is well formed and otherwise drops it. Android and Windows clients do not send it.
`skipsUnknownMessages` (optional bool, in both hellos) says the sender steps over an unknown kind, case or enum value as section 1 describes; absent reads as no. The iPhone app, the Mac host, the Android app and the Windows host send `true`; builds from before the field do not send it.
`ServerHello.quitsApplications` (optional bool) says the host reads `quitApplication`; absent reads as no, and a client sends the command only to a host that set it, because a host that does not set `skipsUnknownMessages` ends the session on an unknown command case. The Windows host sets it because it can end programs, and names a program by its executable file name in lower case (`notepad.exe`), never the shell, a system process or itself.
A client that omits `videoCodecs` is assumed to decode both. A client that lists codecs without the host's choice (HEVC by default)
gets H.264 for the stream it is served; the host restarts capture when the served client needs another codec.

## 8. Commands (`command`, kind 0x06)

JSON of `RemoteCommand` (`RemoteCommand.swift:75-132`). A command is never sent unless its guard holds.

| Case | JSON | Guard |
|---|---|---|
| mouseMove | `{"mouseMove":{"to":{"x":0.5,"y":0.5}}}` | none; coordinates normalized 0..1 of the captured source |
| mouseDown / mouseUp | `{"mouseDown":{"button":0}}` | none; never dropped or reordered |
| scroll | `{"scroll":{"dx":0,"dy":-12.5}}` | none; accumulates when coalesced |
| keyDown / keyUp | `{"keyDown":{"keyCode":36,"modifiers":0}}` | none; macOS virtual keycode |
| textInput | `{"textInput":{"_0":"hello"}}` | none |
| switchSpace | `{"switchSpace":{"direction":"left"}}` | host support |
| switchToSpace | `{"switchToSpace":{"display":1,"index":2}}` | catalog `spaceInfo` present |
| joystickMove | `{"joystickMove":{"dx":0,"dy":0}}` | none |
| setCaptureSource | `{"setCaptureSource":{"_0":{"display":{"_0":1}}}}` | none |
| launchApplication | `{"launchApplication":{"bundleIdentifier":"x"}}` | host support |
| setStreamQuality | `{"setStreamQuality":{"fps":0,"bitrateKbps":8000}}` | none; 0 means keep; host clamps to 100000 kbps and `fps` to 15..120 (a frame rate cap on what is sent; 120 lifts it) |
| setVideoEnabled | `{"setVideoEnabled":{"_0":false}}` | none |
| refreshSpacePreviews, refreshSourceThumbnails | `{"refreshSourceThumbnails":{}}` | none |
| watchSourceThumbnails | `{"watchSourceThumbnails":{"_0":true}}` | none |
| setPrivacyMode | `{"setPrivacyMode":{"enabled":true}}` | host support |
| lockScreen | `{"lockScreen":{}}` | `hostPlatform` in the ServerHello: a Mac (`"macos"`, or absent from a host that predates the field) can lock, a Windows host cannot; no `supportsLockScreen` flag exists |
| requestClipboard | `{"requestClipboard":{}}` | none |
| pushClipboard | `{"pushClipboard":{"text":"x"}}` | none |
| pushClipboardImage | `{"pushClipboardImage":{"png":"<base64>"}}` | none |
| reportDeviceOrientation | `{"reportDeviceOrientation":{"isLandscape":true}}` | none |
| addVirtualDisplay | `{"addVirtualDisplay":{"name":"","width":1170,"height":2532,"startLandscape":false}}` | `supportsVirtualDisplayManagement` |
| removeVirtualDisplay, renameVirtualDisplay | `{"removeVirtualDisplay":{"displayID":5}}` | same |
| performWindowAction | `{"performWindowAction":{"windowID":7,"action":"close"}}` | host support |
| openNewWindow | `{"openNewWindow":{"bundleIdentifier":"x"}}` | host support |
| quitApplication | `{"quitApplication":{"bundleIdentifier":"x"}}` | `quitsApplications` in the ServerHello; force-quits every copy of the app; not replayable in a macro |

Delivery semantics: `mouseMove` and `reportDeviceOrientation` keep only the latest; `scroll` and `joystickMove` sum;
everything else is delivered in order and never coalesced. Mouse moves are limited to about 60 Hz.
Input commands (`isUserInput`) are ignored by a host in observe mode while stream and session controls still work.

`CaptureSource` JSON: `{"display":{"_0":<u32>}}`, `{"application":{"_0":<i32 pid>}}`, `{"window":{"_0":<u32>}}`,
`{"mosaic":{"_0":{...}}}` (`CaptureSource.swift:6-15`). `stableID` strings are `display:<n>`, `application:<n>`, `window:<n>`.

`CaptureCatalog` (`CaptureSource.swift:483`): `displays`, `applications`, `windows`, `installedApplications`, `spaceInfo?`, and the optional
`dockBundleIdentifiers` (the apps the Dock pins, in order) and `runningBundleIdentifiers` (every regular app running, window or not); each list may be absent,
and an absent optional list reads as unknown, not empty. The Windows host sends `runningBundleIdentifiers` as the executable names of the programs that have a window it can offer
(a subset: a minimised or tray-only program is not named) and sends `dockBundleIdentifiers` as the executable names of the programs pinned to the taskbar,
oldest pin first (the taskbar's own order is not read), left out when none can be read. A descriptor has `id`, `kind`, `title`, `subtitle?`, `bundleIdentifier?`, `iconPNGData?` (at most 48 KiB),
`thumbnail?`, `source`, `pixelSize` (real pixels, not points), `isManagedVirtualDisplay`, `isVirtualDisplay`.

Key semantics: `keyCode` values are macOS virtual keycodes and `modifiers` are bits 17 shift, 18 control, 19 option, 20 command;
bit 8 asks for the F-key's printed action (`Modifiers.topRowAction`). See [keymap.md](protocol/keymap.md).

## 9. Other control messages

* `error` (0x0D): `{code, message}`. The code `hostStopped` means the user pressed Stop; the client MUST NOT reconnect.
* `notice` (0x10): `{message?, symbol?, lockedDisplayID?, code?, promptDisplayID?, promptText?}`; a nil message clears a standing condition.
  `promptDisplayID` and `promptText` (the words of a system prompt the picture does not show) ride only with `code` `prompt-outside-picture`.
  The Windows host sends neither: a UAC prompt lives on the secure desktop. Its words and the program asking sit in the memory of the AppInfo
  service, and the `consent.exe` that shows them is started with the service's own process id, not the requester's, so nothing a user process may
  read names them. `code` is optional and added by the Windows host (`captureNoFrames`, `captureRecovering`); a client that does not know it shows the message.
* `frontmostApp` (0x2A): `{name?, bundleIdentifier?, windowTitle?}`, the program in front on the host, sent only to a client whose hello set
  `supportsFrontmostApp`: once on connecting (when the host has one) and again whenever any of the three changes. The Mac fills `bundleIdentifier`
  with the app's identifier; the Windows host fills it with the executable's file name in lower case (`notepad.exe`), `name` with that file name
  without its extension and a capital, and `windowTitle` with the window's caption. The host's own window in front sends nothing. `windowTitle` is
  private to the person and is never logged.
* `unpair` (0x30): empty payload, control lane, never answered. The person pressed Forget on the client: the host removes the pairing, ends the
  shells, chats and routines the client left and forgets its push token, then closes. Sent only to a host whose hello set `unpairsOnRequest`.
* `videoTransport` (0x18): `{transport:"primary"|"control", reason}`. The host may decline.
* `clientState` (0x23): `{"background": true}` or `{"background": false}`, control lane, never answered. An OS may freeze a
  backgrounded client with its sockets open and tell the host nothing, so a client that leaves the foreground says so
  first. A client sends it only on a
  change. On `true` the host stops sending video to that session exactly as for `setVideoEnabled(false)` and allows the
  session 180 s of silence instead of 60 s. On `false` it restores the 60 s limit, resumes video (with a keyframe) unless
  the client had paused the picture itself, and a client that never returns is still reaped at 180 s. A client that keeps
  drawing in the background (picture in picture) sends `false` while it does. No protocol version change.
* `activityToken` (0x24): `{"activity":"session"|"agentChat","pushToken":"<hex>"|null,"pushToStartToken":"<hex>"|null,
  "environment":"production"|"sandbox"}`, control lane, never answered. The keys are always present, null included. It
  hands the host the iOS Live Activity push tokens so the host can keep a card moving through the relay
  (`notifyActivity`, see relay.md) while iOS has the app frozen. A client sends it only once the session is ready, whenever a token appears or changes, and
  again after each reconnect. Both tokens null means the activity ended; a client that still holds a push-to-start
  token keeps sending it with `pushToken` null, so the host can raise a new card. The host pushes only coded state (ids,
  states, counts, times, a short `hostKey` derived from the Mac id), never a Mac name, chat title or reply, and only while
  the phone is not in the foreground. No protocol version change.
* Terminal, file and agent requests and events are JSON enums in `TerminalWire.swift` and `AgentWire.swift`
  (documented by the vectors; a prose reference for each is a follow-up). File paths are POSIX shaped and the permissions
  string is a 10 character `ls -l` style mode. A non-POSIX host presents a virtual tree (`/C:/Users/me`).
* Windows terminals: a session belongs to the client id that created it and survives that client's connection; `list`
  answers a snapshot followed by the retained output (at most 512 KiB, sent in events of at most 32 KiB of raw output, so the base64 and JSON frame stays under 64 KiB). File requests
  are answered only for a running terminal of the client or a scope it opened with `startBrowser` (four per client).
  The host sets `agentChatAgents` only while a `claude` binary can be found (checked at startup, then again on a hello
  once the answer is 10 s old when missing and 5 minutes old when found). Listing, reading, upload (`beginWrite`, `writeChunk`), new file or folder,
  rename and delete (`changeFile`) work. `archiveFolder` zips the folder (deflate, the folder's own name as the top folder, links not
  followed, files that cannot be opened left out) into the host's data folder and answers `archiveReady`; the phone then reads the zip
  with `readRange` in 32 KiB pieces, and the host deletes it after the last piece. A zip over 512 MB, or with more than 65535 entries,
  is answered with `transferFailure`, as is a second zip while two are being made. An upload is limited to 2 GB and 32 KiB
  pieces, replaces its destination in one step when the last byte arrives, and a delete moves to the Recycle Bin.
  The hello of a paired client carries the hardware addresses of the Ethernet and Wi-Fi adapters in `macAddresses`. The host sends
  `pointerReport` to every client, and draws the pointer into the picture as well (Desktop
  Duplication delivers the shape and position beside the image; a window capture has the pointer drawn by the capture itself), so a
  phone sees one pointer in the picture and may also draw its own. It sends `textFocus` and `fieldState` to every client, from UI Automation, with the Mac's rules: where
  focus is when watching starts is recorded and not announced, a password field sends no text and no caret, a terminal sends no
  text, and a field of more than 8000 UTF-16 units sends none; the selection counts UTF-16 units. It reads `activityToken` and
  ignores it. A `videoChunk` on the control lane is reassembled (12 MiB at most) and run as a command, which is how a
  clipboard text or picture too large for one frame arrives.
  A command the host recognises and will not carry out is answered with a `notice` (message, `symbol`, and a `code` where the iPhone has
  words for it, such as `privacyModeFailed` and `displayDisconnected`) that the host clears after 6 s, and never with an `error`
  frame, which ends an iPhone session. `requestClipboard` is always answered. A `previewRequest` `fetch` is answered with a
  `previewEvent` `failure` of reason `notAllowed` carrying the request id.
  The host does not set `pushesTerminalAlertsWhileConnected`: it pushes an alert only while the client is not connected.
* Windows sound: while a client in the foreground is connected the host captures what the PC plays (WASAPI loopback on the default
  playback device) and sends `audioConfig` once (`pcmFloat32`, 48000, 2 channels) and then `audioFrame`s of 960 samples (20 ms) on
  the lane the picture takes, converted to 48 kHz stereo whatever the device mixes in (mono is doubled, wider layouts keep their first
  two channels). The config is sent again only when the route to that client changes (its video connection opens or closes), because
  the clients restart their player on every config. Nothing is sent while the PC is silent. A frame still waiting to be written when
  the next one is ready is replaced by it, as on the Mac. There is no capability flag for sound on either side.
* Windows sources: the catalogue lists `displays` and `windows` (title, the program's name as `subtitle`, size in pixels). A window is
  listed only if it is visible, not minimised or cloaked, titled, a top-level or taskbar window, not the host's own, and the system
  accepts it for Windows.Graphics.Capture. `setCaptureSource` with a window starts it, input is mapped into the window's frame, and a
  window that closes returns the picture to the primary display. `applications` and `installedApplications` are empty, `iconPNGData`
  is absent, and a mosaic source is not offered by the host. A window or display gets a `thumbnail` (240 px across, JPEG, at most
  32 KiB) once a phone has sent `refreshSourceThumbnails`, or `watchSourceThumbnails(true)` (then again every 3 s until it sends false).
* Windows pushes: a chat approval (`approvalRequested`) is pushed through the relay to a phone that registered a token, even while
  it is connected, and a finished turn only when the phone is not in the foreground, with the Mac's words in English and the
  categories `peering.agent.approval.tool|open|yesno` and `peering.agent.finished`. `notifyActivity` is not sent.
* Push registration: `terminalRequest` `registerPushToken` carries opaque bytes. The host hex-encodes them verbatim
  and forwards them to the relay for `notifyDevice`. Android registers the UTF-8 bytes `fcm:` followed by the FCM token.
