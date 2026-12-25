# Android parity: wire, terminal and servers, agent chat, files and share

63 items: W1 to W13 (wire and session layer), T1 to T16 (terminal and servers), C1 to C22 (agent chat and hub), F1 to F12 (files and share). Read from the current iOS working tree and Android at HEAD. Nothing was built or run.

Rules for whoever implements:
- Read the cited iOS file before writing. Do not guess behaviour; where this list and the code disagree, the code wins.
- Layout and behaviour are 1:1 with iOS. New text goes into every locale Android already has, translated from the iOS catalog.
- Tick an item only when its tests pass and its done criteria were seen, or write "not verified" with the reason.

## Order

1. [ ] W1 to W10 (W2 needs W1 and W3; W4 flags go on as W1, W5, W7 land), then W11, W12.
2. [ ] Logic first, can run in parallel: T1, T2; C1 to C5; F1, F3.
3. [ ] UI, parallel by area: T3 to T16, C6 to C22, F2 and F4 to F12. F1 to F4 before the file browsing part of T8 and T9 (same list component).
4. [x] W13 last, with its own plan.

Shared files that parallel agents would collide on: the session layer (W before anything), `strings*.xml`, the nav host, the Android file list component, `ui/kit`.

Not covered here: the Mac host settings card (UI of W1), suggested actions (UI of W5), Spotlight and the file search surface (UI of W6), and the connect screen grow transition that T12 reuses.

## Checklist

## Wire protocol and session layer (W)

Paths: `RC` = `apple/RemoteCore/Sources/RemoteCore`, `AW` = `android/core/wire/src/main/kotlin/pl/dmq/peering/wire`, `AS` = `android/core/session/src/main/kotlin/pl/dmq/peering/session`, `AWT` = `android/core/wire/src/test/kotlin/pl/dmq/peering/wire`.

Encoding rules for every item (already implemented by `AW/SwiftEnumJson.kt`, `WireJson`): a Swift enum case is `{"name":{label:value}}`; a case with no values is `{"name":{}}`; an unlabelled value has key `_0`; a nil optional is omitted, never `null`; UUIDs are uppercase strings; `Data` is padded base64; `Date` is seconds since 2001-01-01 (`JSONEncoder` defaults, `RC/Handshake.swift:232-240`). No protocol version bump: every addition is optional or capability guarded.

A hello flag that asks the Mac to send something new (W4) is set only after the decoder and handler for it exist: one unknown enum case fails the whole message.

Already done: frame kinds 0x01 to 0x2E except 0x2F; `quitApplication` and `quitsApplications`; `readsWallpaper`, `acceptsFileOffers`, `FileOffer`; `dockBundleIdentifiers`, `runningBundleIdentifiers`; routine, changes, commit, push, resume and browse requests and events; `clientState`, `pathPing`, `goodbye`; notice codes; relay messages the phone uses; Space switching and lock commands.

### [ ] W1. `hostSettings` frame 0x2F and the `HostSettings` type
Open: built, but NOT working over QUIC. `windows/crates/peering-wire/src/framing.rs` has no kind 0x2F and the QUIC library closes the link on it, so the hello sets `readsHostSettings` only on a non QUIC link. Fix: add `HostSettings = 0x2F` there, then drop the condition in `LinkRunner.kt`.

(a) New frame kind `hostSettings = 0x2F`, Mac to phone, JSON `HostSettings`, sent only to a hello with `readsHostSettings: true`. All fields optional: `captureResolution` String (`full`, `threeQuarter`, `half`), `captureFrameRate` Int, `captureCodec` String (`hevc`, `h264`), `screenScale` Int, `screenScaleSteps` Int (state only), `keepMacAwake`, `keepAwakeOnBattery`, `keepAwakeScheduleEnabled` Bool, `keepAwakeStartHour`, `keepAwakeEndHour`, `wakeScheduleHour` Int (state only), `keepRunningWithLidClosed`, `lidCloseRuleInstalled` Bool (state only), `sleepNow` Bool (patch only). `applying(patch)` overlays only: captureResolution, captureFrameRate, captureCodec, screenScale, keepMacAwake, keepAwakeOnBattery, keepAwakeScheduleEnabled, keepAwakeStartHour, keepAwakeEndHour. `carriesStreamPreferences` is true when captureResolution, captureFrameRate or screenScale is set. A payload that does not decode is dropped, not fatal. A phone choice store mirrors `PhoneStreamChoices`: `patch` is `captureResolution = "full"` always, plus stored frame rate, codec and screen scale only if the user picked them; `remember` stores only frame rate, scale, codec. At every ready (reconnects too), when `acceptsHostSettings == true`, send `setHostSettings(patch)`. Changing a setting: remember, then if ready and accepted apply optimistically and send. Refresh: send `setHostSettings` with an empty object.
(b) `RC/Framing.swift:110`, `RC/HostSettings.swift`, `RC/ClientSession+Commands.swift:79-82`, `apple/Peering/Session/SessionModel+HostSettings.swift`, `apple/PeeringKit/Sources/PeeringKit/PhoneStreamChoices.swift`.
(c) `AW/Framing.kt`, new `AW/HostSettings.kt`, `AS/controller/FrameRouter.kt`, `SessionEvent.kt`, `HostReports.kt`, `LinkRunner.kt` or `ConnectedLink.kt` (send on ready), new phone choice store in `AS` with a port for persistence. The settings card UI belongs to the settings work item, not here.
(d) `FramingTest` 0x2F; JSON round trip with all fields and `{}`; `applying` keeps state only fields and drops `sleepNow`; choices patch with nothing stored is only `captureResolution`; router emits for good JSON, ignores bad.
(e) Frames decode into session state; choices go out on each ready.

### [x] W2. Four missing `RemoteCommand` cases
Done, not verified against a real Mac. Open: stepping back from the session screen does not yet stop the sound (iOS "watched"); using `raiseApplication` in place of launch belongs to the screen items.

(a)

| Case | JSON | critical | coalescing | userInput |
|---|---|---|---|---|
| raiseApplication | `{"raiseApplication":{"bundleIdentifier":"com.a","windowID":12}}` (windowID omitted when nil) | yes | none | no |
| setHostSettings | `{"setHostSettings":{"_0":{...}}}` | no | none | no |
| setAudioEnabled | `{"setAudioEnabled":{"_0":false}}` | no | none | no |
| setParityGroup | `{"setParityGroup":{"_0":6}}` | no | none | no |

`raiseApplication` needs `ServerHello.raisesApplications == true`; `setHostSettings` needs `acceptsHostSettings == true`. None are blocked by a mosaic. iOS behaviour for `setAudioEnabled`: wanted = this is the Mac on screen, the session is being watched, and sound is not muted; after ready send it whenever wanted differs from the last value sent (last value resets to none on each new connection, so the first is always sent). `setParityGroup` only affects the separate datagram lane, which QUIC sessions do not have: add the case, send nothing.
(b) `RC/RemoteCommand.swift:139-200`, `apple/Peering/Session/MacSession+Derived.swift:11-29`, `apple/Peering/Session/MacSession+PhaseEvents.swift:121`, `apple/Peering/Session/SessionModel+AppActions.swift:28-60` (when raise is used instead of launch).
(c) `AW/RemoteCommandCases.kt`, `RemoteCommandCodec.kt`, `AS/connection/HostCapability.kt`, `AS/controller/ConnectedLink.kt` and the sound mute path (`AS/audio/SoundOutput.kt`, app `ComputerSoundSink.kt`).
(d) `RemoteCommandCasesTest` rows for all four; capability tests (refused without the flag); audio wanted: sent once per change, sent again after reconnect.
(e) Muting stops audio frames from the Mac.

### [ ] W3. Missing `ServerHello` fields
Open: fields, capabilities and the command guard are done. Hiding the virtual display controls in `VirtualDisplaysSection.kt` / `SourcesPanel.kt` is UI and not done.

(a) Optional Bools: `supportsVirtualDisplayManagement`, `raisesApplications`, `searchesFiles`, `acceptsHostSettings`. Nil means no. Virtual display add, remove, rename UI is offered only when `supportsVirtualDisplayManagement == true` (explicit true and nothing else).
(b) `RC/ServerHello.swift`, `apple/PeeringKit/Sources/PeeringKit/VirtualDisplayManagementSupport.swift`, `apple/Peering/Session/MacSession+HostEvents.swift:19`, `apple/Peering/Session/SessionModel+FileBrowser.swift:15`.
(c) `AW/Handshake.kt`, `AS/connection/HostCapability.kt`; app `feature/remote/VirtualDisplaysSection.kt`, `SourcesPanel.kt` (gate).
(d) Hello with and without the keys; gate hidden when nil.
(e) Android shows virtual display controls only for a Mac that declares them.

### [ ] W4. Missing `ClientHello` fields
Open: flags and `SessionController.connect(takingOver = true)` are done. The take over button is UI and not done. `supportsDirectCandidates` is sent since W13.

(a) `takesOver` Bool: true only when the host is already pinned and the user chose to take over from another phone; consumed by one dial. `supportsFrontmostApp: true` (after W5). `readsAgentThinking: true` (after W7). `readsHostSettings: true` (after W1). `supportsDirectCandidates: true` (only with W13). `supportsStreams`: do not send, iOS sends it only for a relayed TLS (not QUIC) connection (`RC/ClientSession+Connect.swift:191-193`) and Android dials QUIC. `sessionRef`: analytics join tag, Android has no analytics, omit.
(b) `RC/Handshake.swift:3-90`, `RC/ClientSession+Connect.swift:200-221`, `apple/Peering/Session/SessionModel+Connection.swift:148-156`, `SessionModel+Dial.swift:135-168`; to find what Mac message offers "take over", follow callers of `takeOverTheLastMac`.
(c) `AW/Handshake.kt`, `AS/connection/ClientConfig.kt`, `HandshakeFrames.kt`, `AS/controller/SessionController.kt` / `ConnectTarget.kt`; the take over button on the failure screen.
(d) Hello JSON per flag; `takesOver` absent for an unknown host and on the dial after the one that used it.
(e) A Mac busy with another phone can be taken over from Android.

### [x] W5. `FrontmostApp` payload

(a) Frame 0x2A (kind exists, payload does not): `{"name":String?,"bundleIdentifier":String?,"windowTitle":String?}`. Kept per session as the Mac's focus; cleared with the session. `windowTitle` is never logged. iOS consumer is the suggested actions context.
(b) `RC/FrontmostApp.swift`, `apple/Peering/Session/MacSession+Events.swift:88-89`, `apple/Peering/Remote/Suggestions/SessionModel+SuggestionContext.swift`, `apple/PeeringKit/Sources/PeeringKit/ActionSuggestionContext+Choice.swift`.
(c) new `AW/FrontmostApp.kt`, `AS/controller/FrameRouter.kt`, `HostReports.kt`. Suggested actions UI belongs to the remote screen work item.
(d) Decode with missing keys; router test.
(e) State holds the latest report.

### [x] W6. Mac file search

(a) Request `{"searchFiles":{"sessionID":U,"query":"q"}}` (sessionID is the browser session, the one from `startBrowser`). Event `{"fileMatches":{"sessionID":U,"query":"q","matches":[{"path":"/Users/x/a","isDirectory":false}]}}`. Send only when `searchesFiles == true` (W3). Drop an answer whose `query` is not the current one.
(b) `RC/TerminalWire.swift:119-131,142-143`, `apple/Peering/Session/SessionModel+FileBrowser.swift:15-25`, `apple/Peering/Terminal/MacSession+TerminalEvents.swift:129`.
(c) `AW/TerminalRequest.kt`, `TerminalEvent.kt`, new `RemoteFileMatch` in `AW/FileWire.kt`, `AS/files`.
(d) Encode and decode vectors; stale query ignored; not sent without the flag.
(e) A query returns matches in session state. UI (search surface) belongs to its own item.

### [x] W7. `thinking` stream payload
Done. The row is kept and hidden; drawing it is the agent section's item.

(a) `{"thinking":{"text":"..."}}`, a whole reasoning block; may also arrive inside `child`.
(b) `RC/AgentStreamEvent.swift:25`, `RC/AgentEvent+Thinking.swift`.
(c) `AW/AgentStream.kt`, `AS/agent/TranscriptReducer.kt` (row: see the reasoning row item in the agent section).
(d) Decode plain and child wrapped.
(e) Transcript keeps reasoning rows. Only then set `readsAgentThinking`.

### [x] W8. Agent queue, spending cap, alert preference
Done (encodings). Nothing sends them yet, `setAlertPreference` included: the agent section owns that.

(a) Type `AgentSpendingCap {"costUSD":Double?,"contextPercent":Int?}` (percent 1 to 100; `isEmpty` when both nil). Requests: `{"queue":{"sessionID":U,"text":"t"}}`, `{"unqueue":{"sessionID":U,"index":0,"text":"t"}}`, `{"setSpendingCap":{"sessionID":U,"cap":{...}}}` (omit `cap` to clear; an empty cap is sent as nil), `{"releaseHeld":{"sessionID":U}}`, `{"setAlertPreference":{"decisionsOnly":true}}` (sent on every ready session and on change). Event: `{"queueChanged":{"sessionID":U,"prompts":["a","b"]}}`.
(b) `RC/AgentRequest.swift`, `RC/AgentEvent.swift`, `RC/AgentSpendingCap.swift`, `apple/Peering/Agent/Guard/MacSession+AgentGuard.swift`, `apple/Peering/Agent/Session/MacSession+Agent.swift:70-90`.
(c) `AW/AgentRequest.kt`, `AgentEvent.kt`, new `AgentSpendingCap.kt`; `AS/agent`. Existing local `PromptQueue.kt` behaviour is decided by the agent section.
(d) Vectors for each, including nil cap.
(e) All five encode, `queueChanged` decodes.

### [x] W9. Plan approval and resumable peek

(a) `{"approvePlan":{"sessionID":U,"approvalID":"a","acceptEditsForTurn":false}}`; `{"peekResumable":{"cliSessionID":"c"}}`; event `{"resumablePeek":{"cliSessionID":"c","events":[AgentStreamEvent]}}` (indexed from 1; empty when the file is gone; decode events with the same unknown case skipping list as `replay`).
(b) `RC/AgentRequest.swift`, `RC/AgentEvent.swift`, `apple/Peering/Agent/Approval/AgentApprovalSheet.swift:40-90`, `apple/Peering/Agent/Hub/ResumableChatPeek.swift`.
(c) `AW/AgentRequest.kt`, `AgentEvent.kt`.
(d) Vectors.
(e) Cases round trip.

### [x] W10. GitHub requests and report

(a) Requests `{"github":{"sessionID":U}}`, `{"githubAction":{"sessionID":U,"action":A}}` where A is `{"createPullRequest":{"draft":false}}`, `{"merge":{"number":7,"headCommit":"sha","method":"squash"|"merge"|"rebase"}}`, or `{"rerunFailedJobs":{"runID":123}}` (64 bit). Events `{"github":{"sessionID":U,"report":R}}`, `{"githubResult":{"sessionID":U,"result":{"action":A,"succeeded":true,"message":"m"}}}`. R = `problem?`, `branch?`, `pullRequest?`, `runs[]`. PullRequest = `number,title,url,state,isDraft,mergeable,reviewDecision?,headCommit,checks{passed,failed,pending}`. Run = `id(64 bit),name,title,status,conclusion?,url`. States stay strings.
(b) `RC/AgentGitHub.swift`, `apple/Peering/Agent/GitHub/MacSession+AgentGitHub.swift`.
(c) new `AW/AgentGitHub.kt`, `AgentRequest.kt`, `AgentEvent.kt`.
(d) Vectors; unknown state string decodes; report with `problem` only.
(e) Round trips. UI is in the agent section.

### [x] W11. LAN keep alive
Done, not verified on a device. The packet is a one byte datagram (the shared Rust connection exposes no bare ping).

(a) On a QUIC session whose current path is LAN, send an ack eliciting packet every 150 ms; pings stay at 1 s. Off LAN nothing extra.
(b) `RC/ClientSession+Liveness.swift:11-40`, `RC/Quic/QuicFrameLink.swift:194-198`.
(c) `android/quic/src/handle.rs` and `lib.rs` (new JNI call using quiche `send_ack_eliciting`), `android/core/quic/.../QuicNative.kt`, `QuicLink.kt`, `QuicControlTransport.kt`, `AS/controller/ConnectedLink.kt`. Needs the native library rebuilt.
(d) Policy test: interval chosen by path and transport; ping cadence unchanged.
(e) Idle LAN session shows stable low latency in the session log.

### [x] W12. Command ordering (verify first)
Done: single threaded, reason written in `SessionCommands.kt`.

(a) iOS now hands drained commands to the sink one thread at a time, in order, so a click cannot overtake the move before it. `AS/connection/SessionCommands.kt` uses a coalescer that is documented as not thread safe; `SessionController.send` calls `offer` from the caller's thread while `ConnectedLink` calls `drain` on a timer. Confirm which dispatchers these run on; if they can differ, guard `offer`, `send`, `drain` with one lock and enqueue to the writer in drain order.
(b) `RC/CommandCoalescer.swift:22-110`, `apple/RemoteCore/Tests/RemoteCoreTests/CoalescerOrderTests.swift`.
(c) `AS/connection/SessionCommands.kt`.
(d) Port the ordering test (concurrent offers keep order, nothing lost).
(e) Either a written reason it is single threaded, or the lock and test.

### [x] W13. Direct path over QUIC (large, do last, plan separately)
Done, see quic-direct.md. Not verified against a real Mac or network. LAN to relay carry over is not part of it and is still missing.

(a) iOS moves a relayed QUIC session onto a direct path and back (LAN, IPv6, forwarded port, punched), probing candidates, announcing its own global IPv6 addresses when `ServerHello.acceptsClientCandidates`, and sends `supportsDirectCandidates` so the Mac announces its mapped address. Android only probes the separate datagram lane, which QUIC sessions do not use, and can only migrate its own source address (`android/quic/src/handle.rs:120-124`). `directCommand` is not needed (lane only, `RC/ClientSession+DirectInput.swift`). The path policy is not restated here: port it from the files below, do not guess.
(b) `RC/Quic/QuicDirectPath.swift`, `QuicDirectPathPolicy.swift`, `QuicDirectPathPolicy+Ranking.swift`, `QuicConnection+Paths.swift`, `HostCandidates.swift`, `RC/Path/*`, `RC/DirectPathSchedule.swift`, `RC/ClientSession+QuicDirectPath.swift`.
(c) `android/quic/src`, `android/core/quic`, `AS/controller`, `AS/relay`.
(d) Port the Swift policy tests from `apple/RemoteCore/Tests/RemoteCoreTests` (QuicDirectPathPolicy tests).
(e) Relay session on the same Wi-Fi moves to LAN and falls back without reconnecting. Emulator cannot prove punching: report as unverified.

## Terminal and server (SSH) screens

Paths: iOS `apple/Peering/...`; Android `android/app/src/main/kotlin/pl/dmq/peering/...` (app), `android/core/...` (core). New user text goes in `res/values/strings_{ssh,terminal}.xml` and every other locale that carries those files. Where iOS says iPhone or Safari, use the wording Android already uses ("phone").

Already done: SSH dialing, host key prompt, known hosts, password and key sign in, key import, biometric and passcode lock, forwards list and tunnels, recovery titles, emulator with scrollback and alternate screen, terminal attention and rename and close on the wire, quick commands, all keys groups and text size.

### [x] T1. Emulator cursor visibility and typed line logic (not verified on emulator.)
(a) VtScreen honours CSI ?25 l/h: snapshot exposes no cursor while hidden; full screen means alternate screen. New TypedLine: typed text appends, delete removes last char, any key press (esc, tab, arrows, panel keys) marks the line lost; Return yields the line unless lost or empty, then resets. Hardware key bytes (HID meaning, map to Android key codes): Enter \r, Esc \u001B, Backspace \u007F, Tab \t, Home ESC[H, PageUp ESC[5~, Delete ESC[3~, End ESC[F, PageDown ESC[6~, Right ESC[C, Left ESC[D, Down ESC[B, Up ESC[A; Ctrl+a..z = 1..26; Alt prefixes ESC; Meta ignored. TerminalProgram.prefersSmallText (first non wrapper word of sudo/doas/env/command/nohup/time, path and VAR=x stripped, in the full screen set).
(b) apple/PeeringKit/Sources/PeeringKit/TerminalTyping.swift:1; TerminalProgram.swift:11-30; apple/RemoteCore/Sources/RemoteCore/TerminalScreen.swift:37-48; TerminalScreen+Parser.swift:144.
(c) core/session/terminal/screen/{VtParser,VtScreen,TerminalEmulator}.kt; new TypedLine.kt and TerminalKeyInput.kt in core/session/terminal; check whether a prefersSmallText port already exists before adding.
(d) Port TerminalTypingTests.swift, TerminalScreenCursorTests.swift and the TerminalProgram cases into core/session tests.
(e) Ported cases pass.

### [x] T2. SSH core: connect stage, step states, screen tail (not verified on emulator.)
(a) Session emits "host key accepted" after verification and before auth. SshConnectStage reaching < signingIn (on host key accepted, never goes back) < openingShell (on connected). SshHostDraft.stepStates for four steps (where: non blank host and valid port; who: non blank user; sign in: password method, or a key, or an existing key unchanged; lock: not passcode, or passcode set), each done/current/pending. Screen tail: last 4 non blank lines, max 60 chars. Preview store per host id: saved on leave, close and screen disappear; removed on delete; never saved and forgotten for a locked host; default line "$ ssh <detail>".
(b) apple/SSHCore/Sources/SSHCore/{SSHConnectStage.swift:2, SSHHostDraft.swift:40, SSHScreenTail.swift:4, SSHHostKeyValidator (onAccepted), SSHSession.swift:41,143}; Peering/SSH/SSHModel+Previews.swift:12-30.
(c) core/ssh: session/SshSession.kt, hostkey/HostKeyGate.kt, model/SshHostDraft.kt, store/ (preview store), session/SshServers.kt.
(d) Port apple/SSHCore/Tests/SSHCoreTests/SSHRedesignTests.swift; fake transport test that stages advance in order.
(e) Server model exposes stage and preview; tests pass.

### [x] T3. Shared tab strip (not verified on emulator.)
(a) Track white 7%, radius 11, padding h8 v6; tab width max(116, track/count), height 32; selected fill white 17% radius 11; 1x16 white 14% separator between two unselected tabs; 9sp bold cross only on the selected tab, leading, 26 wide; tab padding h26; mark 14 wide; gap 6; name 12.5 mono, semibold if selected; bottom hairline white 8%; selected scrolls to centre. No plus button on terminal screens.
(b) Design/TabStrip.swift:6,92,141.
(c) feature/terminal/TerminalTabStrip.kt (underline style today), moved to ui/kit since SSH uses it too.
(d) UI only: preview with 1, 3 and many tabs, long names.
(e) Both terminal screens use it.

### [x] T4. Terminal header (not verified on emulator.)
(a) Replaces the titled top bar: one row, horizontal padding 8 (edgeInset); 40dp round buttons in 44dp hit area, 15sp semibold; back chevron (description "Back"), tab strip filling the middle, cross in danger colour (description "End"); haptic, press scale 0.85.
(b) Terminal/TerminalHeader.swift:4-35.
(c) feature/terminal/TerminalTopBar.kt; feature/ssh/SshSessionScreen.kt header and segmented chips.
(d) None (layout).
(e) No title bar, status line or Terminal/Files/Forwards chips remain.

### [x] T5. Direct typing, key bar and dock (replaces command bar) (not verified on emulator.)
(a) Remove the command input line and history strip. A hidden text field (no autocorrect, suggestions or smart punctuation) sends each typed text at once; delete sends \u007F per char; Return sends \r; hardware keys via T1. On submit: if prefersSmallText set text size tiny BEFORE sending; then (Mac only) note the typed command unless attention is password or screen is full screen: retitle with first 200 chars, clear attention, add to history. Dictation inserts into the line and sends.
Keyboard up: the dock is replaced by a key bar: blue capsule "Done" with chevron down (description "Hide keyboard", 15sp semibold), mic "Dictate", divider 24 tall, esc, tab, ⌃C, ← ↑ ↓ →, then a Return key pinned outside the scroller; rounded container, spacing 6, padding 10, keys 40 high.
Keyboard down: dock 90% width, items "Keyboard", "Keys" (panel), "Files" (on while browsing), then SSH only "Ports" and "New shell" (plus). Dock shows only if shell can type or is browsing. Panels draw over the output without resizing the terminal; panel height 45%, drag handle 38x5 ("Close panel"), drag down over 40 closes. Shell disabled: keyboard dismissed.
(b) Terminal/TerminalControls.swift:6-207; TerminalTypingCapture.swift:6; TerminalTyping.swift; Mode/RemoteDockControls.swift:25-100; Terminal/MacSession+Terminal.swift (noteTypedCommand).
(c) feature/terminal/{TerminalDeck,TerminalCommandBar,TerminalDock,TerminalKeys,TerminalKeyboard,TerminalPage}.kt; reuse feature/remote/{KeyboardBar (StripKey), SessionDock, dictation/*}.kt; core/session/terminal/TerminalSessions.kt.
(d) core/session test: submit retitles/records, skipped for password and full screen; small text applied before the Return.
(e) Emulator: typing appears in the shell per character; old command bar files deleted. History stays reachable from the hub history screen.

### [x] T6. Keys panel inside the dock (not verified on emulator.)
(a) Not a sheet: same content as the current all keys (quick commands, "Move the cursor", "Delete", "Shell and programs", "Pages and ends", text size) with a close control; running a quick command closes the panel; "Edit"/"Add" opens the quick command editor sheet. Verify group keys and bytes against iOS one by one; cards filled, not outlined.
(b) Terminal/TerminalAllKeys.swift:6-181.
(c) feature/terminal/TerminalAllKeys.kt (PeeringSheet, outlined keys today), QuickCommandEditor.
(d) Existing key spec tests, extended for any byte difference.
(e) Opens from dock "Keys" on both screens.

### [x] T7. Terminal output view (not verified on emulator.)
(a) 12 padding; lines not wrapped, horizontal scroll; blinking cursor (0.55s, ink 65%, width of "M", line height) at the cursor cell while running and not hidden; tap raises keyboard; drag dismisses it; follows bottom within 24 slack unless scrolled up (typing returns to bottom); size measured on the output area; SSH rows only grow after the first measurement. Empty and running: starting view, 13 mono, "Starting login shell" (SSH: "Connecting to <name>"), caret 9x16 lit 0.62 of each 1s, dots cycle every 0.4s; cross fade to output.
(b) Terminal/TerminalScreen+Log.swift:8-99; TerminalCursor.swift:6; TerminalStarting.swift:5; SSH/SSHTerminalScreen.swift:76-163.
(c) feature/terminal/{TerminalCanvas,TerminalStates}.kt.
(d) Pure follow-bottom rule tested if not already.
(e) Emulator: cursor follows typing, hidden in htop, long lines scroll sideways.

### [x] T8. Mac terminal screen (not verified on emulator.)
(a) Header + strip + output + controls; no toolbar title. Marks: starting spinner; attention lock (password) or question mark circle in accent; failed triangle danger; running terminal icon secondary; stopped ink 30%. Name colour: attention accent, failed danger, stopped ink 30%. Double tap renames; long press menu "Rename", "End"; rename dialog "Rename", field "Name", Cancel/Save. Ended view: "This terminal has ended." / "Open a new one from Mac terminals.". End dialog only if running or has output: "End <name>?", "Keep it"/"End", "The shell running in it stops. Your Mac and the rest of the terminals are left alone."; otherwise close and leave. If the shown shell goes away, switch to the first, else leave. Files in the dock browses in place (see T9 browsing rules, Mac wording; file search is a W item).
(b) Terminal/TerminalScreen.swift:52-179; +Tabs.swift:7-90; +Browsing.swift:10-158; TerminalEndPrompt.swift:5.
(c) feature/terminal/{TerminalRoute,TerminalPage,TerminalStates}.kt.
(d) Tab selection after close is already in TerminalSessions.onClosed: add a test if missing.
(e) Depends T3 to T7; behaviour above seen in emulator.

### [x] T9. SSH session screen (not verified on emulator.)
(a) No top app bar, hub tab bar hidden. Header: back leaves the shell (keeps it running; ended shells are removed, previews saved), cross asks to end only while the shell can type. Strip lists all open shells; marks: connecting spinner, live terminal icon, ended triangle; long press only "End". End dialog detail: "The shell on the server stops, along with anything running in it. Your other shells are left alone." Keyboard raised on open if it can type. Dock "Ports" icon: warning triangle if any forward failed, filled if any running, else outline. "New shell" opens another on the same host without passing the lock (stored credential, else password prompt).
Browsing: file panel replaces the terminal, bar with ⌃C, esc, tab above search; ended: "This shell has ended. Open a new shell to browse the server's files."; delete hint "This cannot be undone on the server."; navigate sends "cd -- <quoted>\r"; reveal types the quoted path without Return and raises the keyboard; run sends the command to the current shell and leaves the browser.
(b) SSH/SSHTerminalScreen.swift:25-184; +Chrome.swift:4-57; +Tabs.swift:9-65; +Browsing.swift:18-127; SSHModel+Intents.swift:18-21; SSHModel+Connecting.swift:101-132.
(c) feature/ssh/{SshSessionScreen,SshHub,SshFiles,SessionStates}.kt; core/ssh/session/SshServers.kt (one LiveServer per host today: must support several shells per host and switching across hosts).
(d) core/ssh tests: second shell skips lock, close picks next selection, ending one shell leaves others and forwards per iOS endForwards.
(e) Two shells on one host and one on another switch from the strip.

### [x] T10. Ended panel (not verified on emulator.)
(a) Replaces output when there is none, else sits compact below the log. 40 icon in 96 circle (power plug / shield warning / person key / network off). Titles: "This shell has ended" (had been live), "Server not found", "Nothing is listening on that port", "Server unreachable", "The server did not answer", "Sign-in turned down", "The server's key has changed", "Key not trusted", "Could not connect"; reason selectable. Recoveries: retry only if no failure or had been live, else the failure's list; first is the accent button with icon, rest quiet links; labels "Reconnect"/"Try again", "Sign in again", "Forget old key", "Edit server". Forget dialog: "Forget the old key?", "Only if you know why it changed, such as a server you reinstalled. The next connection shows the new key's fingerprint for you to check before anything is sent.", "Forget and connect" (destructive), "Cancel".
(b) SSH/SSHShellEndedPanel.swift:20-128; SSHModel+Recovery.swift.
(c) feature/ssh/SessionStates.kt (EndedCard, EndedBanner); strings_ssh_recovery.xml.
(d) core/ssh test of the failure to recovery list.
(e) Each failure kind shows the matching title and actions.

### [x] T11. Ports panel in the dock (not verified on emulator. No "Starting" forward state.)
(a) Heading "Open this iPhone's Safari on a service the server can see." (phone/browser wording); row: 9 dot (stopped white 18%), name, mono detail, state "Stopped"/"Starting"/"Running" (or problem, or failure reason), Stop/Start button 36 high, disabled while starting; "Add a forward" saves and starts; footer "A forward runs while this shell does. Closing the shell, or leaving the app for long enough, ends it, and nothing here can run in the background.". Replaces the Forwards tab.
(b) SSH/SSHPortsPanel.swift:15-113; SSHForwardEditor.swift; Session/HostWireText+SSH.swift:12-19.
(c) feature/ssh/ForwardsScreen.kt (switches in a tab).
(d) Existing tunnel tests; add save-and-start if untested.
(e) Start/Stop from dock works; old tab gone.

### [x] T12. Connecting stage (not verified on emulator. Grow-from-card transition not done.)
(a) Only while connecting and this is the only open shell: name large title, mono detail, live terminal, "Cancel" closes; max width 420. Live terminal: types "ssh <detail>" over about 500ms, caret 9x18 blinking 0.55s, then "Reaching the server", "Signing in", "Opening the shell" appear up to the current stage; past lines secondary with green check, current with caret; 15 mono, padding 18, black 60% radius 22, window dots, spacing 14; reduced motion shows the command at once. It grows from the tapped card (reuse the same grow transition the connect screen port builds: App/GrowFromCard.swift:4).
(b) SSH/SSHConnectingStage.swift:5-36; SSHLiveTerminal.swift:5-79; SSHGrowFromCard.swift.
(c) feature/ssh/SessionStates.kt (spinner today).
(d) Stage logic covered by T2.
(e) Emulator against a real or fake server shows the three lines in order. Depends T2.

### [x] T13. Server cards, empty state, menu, tour (not verified on emulator. Tour targets not done: Android has no tab tour.)
(a) Title "Servers"; bar plus button only when list is non empty ("Add a server"); section label "Your servers"; spacing 20, padding 18. No separate open shells section; a deleted host with a shell still open stays listed. Card: filled white 7% radius 24, or accent (danger if ended) at 28% when a shell exists; terminal picture (min height 124, window dots, 11 mono white 75%, black 60% radius 18, padding 12; locked: lock 28 + "Locked"); name title2 max 2 lines; 8 dot (connecting caution, live green, ended danger, none white 30%) + mono detail; capsule "Connecting…" / "Open · tap to return" / "Ended · tap to look"; bottom row (44 high, spacing 8) "Shell", "Files", "Ports" (open then show that panel once live, keyboard down). Menu (44 round ellipsis, top right): "End <title>" per shell, "New shell", "Edit…", "Public key…" (key only), "Forget how to sign in", "Forget its key", "Delete…". Tap returns to the open shell, else lock gate, else connect. Empty card: picture "$ ssh you@your-server", "Your servers, one tap away", "A Linux box, a Raspberry Pi, a cloud server. Add it once and a tap opens a shell on it.", button "Add a server". Tour targets serversList and serversAdd only.
(b) SSH/SSHTab.swift:38-224; +Rows.swift:6-73; SSHServerCard.swift:17-108; SSHTerminalPicture.swift; SSHModel+Lock.swift:28-47; PeeringKit/Sources/PeeringKit/Tour.swift:8-9,84-95.
(c) feature/ssh/{ServersTab,ServersScreen,SshHub}.kt; Android tour definitions.
(d) core/ssh test: request open with a panel returns to the existing shell and keeps the pending panel.
(e) Emulator shows empty, idle, connecting, open, ended and locked cards. Depends T2.

### [x] T14. Password, host key and lock sheets (not verified on emulator.)
(a) Password: "Sign in", host name title2, mono detail, field "Password" shown in clear, "Remember it" default ON each time, "Connect"/Cancel. Host key: title "New server", "Is this the right machine?", body as ssh_hostkey_body, algorithm + 14 mono selectable fingerprint on black 60% radius 16, "Trust", not dismissible by swipe or scrim. Lock: lock icon 22 in 60 circle, name, mono detail; passcode: 6 dots 14 (stroke 1.5, spacing 14, danger when rejected), "The passcode you set for this server, not the one for your iPhone." / "That passcode is not right for this server.", pad keys 68, row gap 14, key gap 22, 28 digits, haptic, delete key; no device unlock link on the passcode sheet. Biometrics sheet: only "Unlock with <name>", "This server is locked to the owner of this device." or "This iPhone has no passcode set, so there is no way to answer this server's lock. Set one in Settings, or turn the lock off for this server."
(b) SSH/SSHTab+Prompts.swift:17-112; SSHLockSheet.swift:12-146; SSHPasscodePad.swift:9-104.
(c) feature/ssh/{ServerPrompts,ServerQuestions,LockSheets,PasscodePad}.kt.
(d) None beyond existing.
(e) Sheets match; remember defaults on.

### [x] T15. Four step host editor (not verified on emulator.)
(a) Sheet, "Add"/"Save" and Cancel; "Add a server"/"Edit server", "Four short steps. Nothing is installed on the server."; numbered guide steps with T2 states: 1 "Where is it?" (Host hint box.example.com, Port hint 22, numeric); 2 "Who signs in?" (User hint root, Name hint "Optional"); 3 "How do you sign in?" segmented Password/Key; password shown in clear, hint "Password" or "Leave empty to keep the saved one", "Remember it" default on; key card with "Replace"/"Remove" or "Add a key"; 4 "Lock it on this iPhone" picker "Ask for": Nothing/Passcode/<biometric name>, passcode "Set"/"Change". Then "Port forwards" card: empty "None. This server opens no ports on this iPhone.", rows (name, detail, switch), tap edits/deletes, "Add a forward", footer differs if any enabled. Problem sentence in caution colour only after host or user typed. Copy footers and problem sentences verbatim from the iOS file.
(b) SSH/SSHHostEditor.swift:77-147; +Steps.swift:5-208; +Footers.swift:4-42; SSHForwardsCard.swift (whole).
(c) feature/ssh/{HostEditorSheet,SshText}.kt; core/ssh model/{SshHostDraft,SshHostForm}; ui/kit/GuideStepRow.kt (exists).
(d) core/ssh: form saves password with remember, keeps saved one when left empty, forwards round trip.
(e) Add and edit on emulator; depends T2.

### [ ] T16. Smaller terminal hub changes (partly: placeholder, sidebar width, refused listing done; End and page icons already matched; tile grid and history sheet do not exist on Android; not verified on emulator)
Placeholder swell, sidebar width and scope retry are in commit 27a4468a. Open: hub tile grid heights and history sheet, which belong to feature/agents (C16, C17).
(a) Agents page placeholder: filled white 7% card, no outline, still on reduced motion. Grid tile menu "Close" becomes "End". Split view sidebar 360, roomy min(480, max(360, 42% width)). Tile height 230, roomy 320. Refused file listing shows the browse failure with retry and reopens the file scope. History sheet uses the form sheet background. Page icons: agents sparkles, terminals terminal, files folder. File search event handling is a W item.
(b) Terminal/{AgentsPagePlaceholder,HubChatGrid,HubSplitView,HubTile,HubTabs,MacSession+FileBrowsing,TerminalHubScreen+History}.swift.
(c) feature/terminal and the Android hub files; confirm each gap before editing (not compared file by file).
(d) core/session test for failed listing state if missing.
(e) Each line checked against Android.


### Undecidable from code (terminal and servers)
- TerminalFailureCard uses Apple's on-device model (TerminalAssistant); no Android equivalent in the repo. Assume left out unless the owner says otherwise.
- Android icons for the SF Symbols and the look of glass surfaces (use existing tonal surfaces).
- Android wording for "Face ID", "Safari", "keychain", "this iPhone".
- Whether Android back gesture from a shell equals the header back (assume yes).

## Area 3: agent chat and agents hub

Path abbreviations:
IA = apple/Peering/Agent, IT = apple/Peering/Terminal, KIT = apple/PeeringKit/Sources/PeeringKit,
AA = android/app/src/main/kotlin/pl/dmq/peering/feature/agents,
AS = android/core/session/src/main/kotlin/pl/dmq/peering/session/agent.

Shared rules: every user visible string goes into strings*.xml for all locales already present (take translations from the iOS catalog). Wire cases named here are added by the parent (W items). Animations respect reduced motion. Include the uncommitted iOS changes. Read the cited iOS file before writing each item.

Already done (verify strings only): approval allow/deny and question flow, permission mode wire and detail copy, context meter values, follow up logic, suggestions and saved templates, rename and close, usage sheet, changes diff with comments, commit and push, To review marks, routines, preview, attachments, slash and mention hints, subagent sheet, tool cards, turn summary, resume with open elsewhere confirm, chat switcher grid.

### Session logic first

### [x] C1. Queue held by the Mac
Built and unit tested on android-agents; not seen on an emulator or against a computer.
(a) Sending always sends `queue` (trimmed). Too long: failure "That message is too long to send. Shorten it and try again." Mark prompt sent only when state is not working or awaitingApproval. The list comes from `queueChanged`; remove sends `unqueue(index, text)`. Delete the local release on turn end. Queued row: dashed border white 0.2, dash [4,3], radius 14, content opacity 0.6, pulsing clock 9pt, caption 10.5 white 0.4 "Queued, %d of %d, not started" or "Queued, starts when this turn ends"; long press menu "Remove from queue" (destructive); a11y hint "Queued, not started yet".
(b) IA/Session/MacSession+Agent.swift:62-84, IA/Session/MacSession+AgentEvents.swift:125
(c) AS/PromptQueue.kt, AS/AgentChatIntents.kt:15-25, AS/AgentChatTranscriptEvents.kt:33-38, AA/TranscriptRows.kt (QueuedPromptRow)
(d) session test: send while working issues queue, list follows queueChanged, unqueue carries index and text, too long fails, nothing sent twice on turn end.
(e) no client side queue remains; row matches; remove works against a real Mac host.

### [x] C2. Thinking blocks
Built and unit tested on android-agents; not seen on an emulator or against a computer.
(a) Set `readsAgentThinking` in ClientHello. Handle the `thinking` stream payload; consecutive blocks merge with "\n\n", including inside subagent children. Row: collapsed header brain icon, "Thinking" (13 medium), chevron rotating 90 on expand, white 0.5; expanded text 13 white 0.55, selectable; padding 11x8, radius 14, border white 0.07; long press "Copy".
(b) IA/Transcript/AgentReasoningRow.swift, KIT/AgentTranscript.swift:133-141
(c) AS/TranscriptRow.kt, AS/TranscriptReducer.kt, AA/TranscriptList.kt, AA/TranscriptRows.kt
(d) reducer: merge, separation by another item, child nesting.
(e) rows appear collapsed and expand.

### [x] C3. Quote citation logic
Built and unit tested on android-agents; not seen on an emulator or against a computer.
(a) clipped(): trim, cap 1200 chars plus the ellipsis character. message(quote, reply): quote lines prefixed "> " (empty line ">"), blank line, reply. split(): leading ">" block, else trailing ">" block.
(b) KIT/AgentCitation.swift
(c) new AS/AgentCitation.kt
(d) port the iOS cases from apple/PeeringKit/Tests (search AgentCitation).
(e) Kotlin output equals Swift output for those cases.

### [x] C4. Spending guard, limit warning, decisions only alerts
Built and unit tested on android-agents; not seen on an emulator or against a computer.
(a) Cap parsing: cost strips "$", locale decimal, finite and > 0; percent strips "%", 1..100. Cost checked first (spent >= cap), then context percent >= cap. Five hour warning: window label "5 hours", thresholds 80 and 95, highest reached, key "<resetsAt epoch or unknown>-<threshold>", keep 40 given and dismissed keys; notify once per key only while the app is not active (id peering-agent-limit-<key>). Persist caps per host under "Peering.agentSpendingCaps"; skip the legacy unkeyed merge. After every session listing: drop caps for gone chats, send `setAlertPreference`, resend `setSpendingCap` per cap. Empty cap sends nil. `releaseHeld` sends held messages. Settings toggle "Notify me only for decisions" (hand icon, key agentDecisionsOnly) sends the preference to all ready sessions.
(b) KIT/AgentSpendingGuard.swift, KIT/AgentLimitWarning.swift, KIT/AgentGuardStore.swift, IA/Session/MacSession+AgentGuard.swift, apple/Peering/Settings/SettingsTab+System.swift:41-42
(c) new AS/guard files, AS chat intents and events, feature/settings (SettingsStore, SettingsPresenter, screen)
(d) parsing, cap decision, threshold and once only logic, resend after listing.
(e) caps survive restart and reconnect; toggle reaches the host.

### [x] C5. Small session behaviours
Built and unit tested on android-agents; not seen on an emulator or against a computer.
(a) Leaving a chat that is loaded, has an empty transcript and no queue closes it (no empty chats left behind). Loading state gives up after 8 s and shows the empty chat. Ending a chat: pause (to history) if it has a conversation, is not working and not paused, else close. The chat menu has no separate "stop to history" item.
(b) IA/Session/MacSession+Agent.swift:157-162, IA/Chat/AgentChatScreen.swift (AgentChatPhase, menu), KIT/AgentEndAction.swift
(c) AS chat intents, AA/ChatPresenter.kt, AA/ChatTopBar.kt
(d) unused close rule, timeout with a test clock.
(e) as described.

### Chat screen

### [x] C6. Header menu and chip row (depends C4 for the Spending cap item)
Built and unit tested on android-agents; not seen on an emulator or against a computer.
(a) Title: agent name 15 semibold, 1 line; under it 11 monospaced secondary with middle truncation: "<mode title> · <directory>" when more than one mode, else directory. Mode = current, else first supported, else manual. Menu order: model submenu (only agent claude or codex; label short model or "Default"; "Default", suggestions with check, divider, "Custom…"), permissions submenu (only if more than one mode; title, detail, icon or check), divider, "Usage and limits", "Spending cap", "Changes", "Web preview", "Rename", divider, "End chat" (destructive). Button a11y "Chat options". Custom alert: title "Model", field "Model name", "Cancel"/"Use", message "Whatever this Mac's agent accepts, exactly as you would type it there." Claude suggestions claude-fable-5-1, claude-opus-5-5, claude-sonnet-5-5, claude-haiku-4-5; codex uses host choices; short name strips "claude-" and date suffix, "4-1" becomes "4.1". Remove the model and permission chips over the composer. The row above the composer exists only when follow ups or Watch on Mac exist: horizontally scrolling chips, context meter at the end; side padding 8, bottom 6.
(b) IA/Chat/AgentChatScreen.swift:80-101, IA/Chat/AgentChatScreen+Options.swift, IA/Composer/AgentPermissionModeMenu.swift, KIT/AgentModelName.swift
(c) AA/ChatTopBar.kt, AA/OptionsBar.kt (delete chips, keep dialog and meter), AA/Composer.kt, AA/FollowUpBar.kt, AA/ChatScreen.kt, AA/PermissionModeCopy.kt
(d) header detail string, model short name and suggestion list, row visibility.
(e) no chips over the composer; model and mode settable only from the menu.

### [x] C7. Paused, expired and ended states
Built and unit tested on android-agents; not seen on an emulator or against a computer.
(a) Expired: blue capsule h48 "Continue in a new chat", message "Claude Code can no longer reopen this conversation. You can read it here."; it opens a new chat in the same folder with a recap draft: last 3 exchanges, 400 chars each, lines "I am continuing a conversation that can no longer be reopened. This is where it left off.", "I asked: ", "You answered: ", "Please carry on from here." Paused: "Continue this chat" (play icon) and "Stopped. Continuing makes the agent read the whole conversation again, which uses tokens."; composer hidden until tapped. Pause notice "Stopped and moved to history. Send a message to pick this chat up where it left off." Ended: "This chat has ended." / "Start a new one from Mac terminals." End confirm detail "The agent stops working on your Mac. The Mac and the rest of the chats are left alone."
(b) IA/Chat/AgentChatScreen+Expired.swift, IA/Chat/AgentChatScreen+BottomBar.swift, KIT/AgentExpiry.swift, KIT/AgentRecap.swift, KIT/AgentPause.swift, IA/Session/SessionModel+AgentChat.swift:41-46
(c) AS/AgentPause.kt, new AS/AgentExpiry.kt and AgentRecap.kt, AA/ChatPresenter.kt, AA/ChatScreen.kt, ComposerDraftStore (seed)
(d) recap builder, expiry detection, state selection.
(e) each state reachable and matching; no Android expired or paused bar exists today.

### [x] C8. Quote card, Cite, blue user bubble (depends C3)
Built and unit tested on android-agents; not seen on an emulator or against a computer.
(a) Long press menus: user message "Copy", "Cite", "Ask again" (when sending is possible); reply "Copy", "Cite". Cite adds a per chat quote, shows the card above the composer (padding h16, bottom 8, move and fade) and focuses the field. Card: "❝" glyph 11 semibold white 0.45; text 13.5 white 0.7, line spacing 2, 4 lines, tap toggles; remove X 22x22 a11y "Remove the quote"; padding 12x9, fill white 0.07, radius 14, no border; a11y "Quoted: <text>". Send merges with C3 then clears. Sent user message: file chips, quote card, text bubble (bubble hidden when text empty). User bubble filled accent blue, radius 14, padding 12x9, no border.
(b) IA/Transcript/AgentQuoteCard.swift, IA/Transcript/AgentTranscriptRow.swift:22-100, IA/Chat/AgentChatScreen+Composer.swift
(c) AA/TranscriptRows.kt (UserBubble, reply menu), AA/ComposerPresenter.kt, AA/Composer.kt, new AA/QuoteCard.kt
(d) draft merge and clear, split on render.
(e) round trip visible in the transcript.

### [x] C9. Plan approval sheet
Built and unit tested on android-agents; not seen on an emulator or against a computer.
(a) When the tool is ExitPlanMode: subtitle "Has a plan for you to approve"; buttons "Keep planning" (deny) and "Approve plan" (`approvePlan` allowEdits false); text button "Approve and allow edits for this turn" (14 medium white 0.85, h40, allowEdits true) with caption "Edits go through without asking until the turn ends. Commands still ask." Other subtitles: "Wants to run on your Mac", "Question %d of %d", "Asks a question". iOS shows no risk label: remove Android's if it is rendered.
(b) IA/Approval/AgentApprovalSheet.swift
(c) AA/ApprovalSheet.kt, AA/ApprovalPresenter.kt, AA/ApprovalUi.kt
(d) presenter: plan branch and both approve variants.
(e) notification tap for a plan still opens the app, not an inline approve.

### [x] C10. Guard banner and Spending cap sheet (depends C4)
Built and unit tested on android-agents; not seen on an emulator or against a computer.
(a) Banner at the top of the bottom tray. Cap row: gauge icon caution colour, 12 semibold "This chat has spent $X, past its cap of $Y." or "This chat's context is %d%% full, past its cap of %d%%."; then "%d waiting message(s) are held until you send them on." or "Messages you queue now wait for you to send them on." (white 0.55); button "Send next" when waiting > 0. Limit row: hourglass, "%d%% of the five-hour limit used", "Your agents may stop until the limit resets." or "Your agents may stop until it resets at %@.", X 28x28 a11y "Dismiss" (persisted). Rows: spacing 10, text 12.5 white 0.85, padding 12x9, radius 12, border white 0.16, stack spacing 6, bottom 8. Sheet: title "Spending cap", two fields placeholder "No limit", headers "Cost in US dollars", "Context, percent of the window", footer "When a turn ends past either cap, Peering warns you here and holds the messages waiting in this chat until you send them on.", "Remove cap" (destructive, if set), Cancel, Save.
(b) IA/Guard/AgentGuardBanner.swift, IA/Guard/AgentSpendingCapSheet.swift
(c) new AA/guard/, AA/ChatScreen.kt
(d) banner state derivation.
(e) both rows and the sheet match.

### [ ] C11. Working row, scrolling, composer chrome, dictation
Partial: the newest reply does not stream in as typed text.
(a) Tapping the working row hides it until the turn ends (a11y action "Hide"). Newest reply that arrives while on screen and working streams in as typed text. Long transcripts are windowed and older rows reveal at the top; jump to latest control; new rows animate in. Bottom area is one tray: radius InputBar height/2 + 8, inner inset 8, outer margin 16. Dictation: a pause leaves text in the draft; Done sends it. Read each iOS file before changing.
(b) IA/Chat/AgentChatTranscript.swift, IA/Transcript/AgentMotion.swift, IA/Chat/AgentChatScreen+BottomBar.swift:14-100, IA/Chat/AgentChatScreen+Composer.swift
(c) AA/TranscriptList.kt, AA/StickToBottom.kt, AA/Composer.kt, AA/ComposerDictation.kt, AS DictationSplice
(d) hide until turn end, window size logic, dictation done sends versus pause keeps.
(e) behaviour matches side by side with the simulator.

### [x] C12. Chat switcher button and gestures
Built and unit tested on android-agents; not seen on an emulator or against a computer.
(a) Replace the grid icon with a 24x24 rounded square (radius 7, 1.5 border) showing the open chat count (paused excluded), shown when count > 1, blue 9pt dot when another chat waits for approval, a11y "%d chats open". Pinch in (scale < 0.75) or swipe up on the composer (> 70, horizontal < 50) opens the grid. iOS shows no tab strip in the chat: remove ChatTabStrip after confirming no iOS equivalent.
(b) IA/Chat/AgentChatScreen+Tabs.swift
(c) AA/ChatTopBar.kt, AA/ChatScreen.kt, the ChatTabStrip file, AA/ChatSwitcherSheet.kt
(d) count and dot rule.
(e) as described.

### [ ] C13. Watch on Mac and Back to chat
Not done: needs cross activity navigation in ui/nav and feature/remote, outside feature/agents.
(a) Chip offered when transcript state is idle and the last turn (since the last user item) has a reply: first in the row, "Watch on Mac" (display icon), h30, 12.5 medium, fill white 0.06, border white 0.22. Tapping switches to screen mode without changing the remembered mode and closes the hub. A "Back to chat" pill (chevron left, 14 semibold white, h38, padding h16, border white 0.16, 88 from top, slide and fade) restores mode and chat. Visit ends if the hub is opened another way or the active Mac changes.
(b) KIT/SessionMode/ChatWatch.swift, apple/Peering/Remote/RemoteScreen+Watch.swift, apple/Peering/Remote/Watch/BackToChatPill.swift
(c) new session ChatWatch, AA/FollowUpBar.kt, feature/remote screen and mode state (coordinate with the remote area owner)
(d) isOffered, mode restore, end conditions.
(e) full round trip on the emulator.

### Empty chat

### [x] C14. Animated mesh backdrop (uncommitted iOS)
Built and unit tested on android-agents; not seen on an emulator or against a computer.
(a) Mesh 3 wide by 4 high, 520dp tall at the top behind the empty chat, under the status bar, fade in 1400 ms ease out, masked opaque 0 to 0.5 then clear at 1, not touchable, no semantics. w(speed, phase, reach) = sin(t*speed+phase)*reach. Points row 0: (0,0), (0.5+w(0.41,0,0.28), 0), (1,0). Row 1: (0, 0.33+w(0.53,1,0.12)), (0.5+w(0.67,2,0.32), 0.3+w(0.47,3,0.16)), (1, 0.33+w(0.37,4,0.12)). Row 2: (0, 0.66+w(0.43,5,0.1)), (0.5+w(0.59,6,0.3), 0.66+w(0.71,7,0.14)), (1, 0.66+w(0.5,8,0.1)). Row 3: (0,1), (0.5,1), (1,1). Colours per row are page backdrop mixed toward the agent hue by (0.12, 0.34, 0.08), (0.46, 0.72, 0.22), (0.10, 0.40, 0.30), (0, 0, 0). Hues RGB: claude (0.84,0.45,0.31), codex (0.36,0.72,0.62), gemini (0.45,0.50,0.95), opencode (0.78,0.68,0.40), other accent.
(b) IA/Chat/AgentBackdrop.swift, IA/Chat/AgentEmptyChat.swift
(c) new AA/AgentBackdrop.kt, AA/EmptyChat.kt
(d) pure points and colours functions at fixed t.
(e) visually comparable to the iOS simulator; static with reduced motion; frames stop when not visible.

### [x] C15. Empty chat layout and motion (depends C14)
Built and unit tested on android-agents; not seen on an emulator or against a computer.
(a) Mark tile 88x88 radius 28, fill white 0.14, gradient border 0.55 to 0.1, mark 44, floating (offset sin(1.5t)*4, scale 1+sin(1.5t+1)*0.015), two rings (period 3.6 s, second offset 0.5; size 88+72p, radius 28+22p, white 0.4*(1-p), 1dp), orbit dot 5dp at (66cos 0.9t, 36.3 sin 0.9t); group scaled 0.8 in height 100. Title display 30, tracking -0.9, "What are we working on?" or "This chat has ended". Composer focused: compact, guide and suggestions hidden. Entrance per element: opacity, offset 22, scale 0.94, spring response 0.55 damping 0.72, delay 0.05 + order*0.06 (tile 0, title 1, note 3, guide 4, rows 4+i, templates 7). Guide dismissal persisted as "Peering.chatGuideSeen". Guide items: "How much it asks first" / update detail to match where the control now is (see Undecidable), "Type / or @" / "A slash lists the agent's commands. An at sign points it at a file in the folder.", "See what it changed" / "More, then Changes, shows the files the agent edited." Guide title "Before you start", button "Got it" (blue capsule h44). Rows: 34x34 tile radius 10, title 14.5 semibold, detail 12 white 0.5, arrow 11, height 62, radius 16, no fill, gradient border white 0.16 to 0.05, press scale 0.97 opacity 0.8.
(b) IA/Chat/AgentEmptyChat.swift, IT/HubGuideCard.swift:127-149, IA/Transcript/AgentMotion.swift:134-145
(c) AA/EmptyChat.kt, AA/HubGuidePresenter.kt
(d) guide persistence.
(e) matches simulator in normal, compact and ended states.

### Agents hub

### [x] C16. Chat grid (depends C5)
Built and unit tested on android-agents; not seen on an emulator or against a computer. No zoom transition from tile to chat.
(a) Section "Chats", 2 columns spacing 12, section top 20, paused chats excluded. Tile face h230 (320 wide layouts), radius 22, accent tint when waiting for approval, window bar 28, miniature of recent items (digest face when empty), footer: state mark 18, title 12 semibold, blue hand icon when waiting. Drag to reorder (persisted tab order). Long press: "New chat here", "Rename", "End" (destructive; to history per C5). Zoom transition tile to chat, corner 22.
(b) IT/TerminalHubScreen+Chats.swift, IT/HubChatGrid.swift, IT/HubTile.swift, IA/ChatZoom.swift, KIT/AgentTabOrder.swift
(c) AA/HubList.kt, AA/SessionCardRow.kt (replace), reuse AA/ChatMiniature.kt and AA/ChatSwitcherCard.kt, AS tab order
(d) order and move logic (port AgentTabOrder cases).
(e) grid matches; reorder survives restart.

### [x] C17. History folder, paused peek
Built and unit tested on android-agents; not seen on an emulator or against a computer.
(a) History = Mac conversations not possibly open elsewhere plus paused chats, newest first, capped to the iOS history limit, shown as one folder tile (face h168: count capsule, first 4 titles 12 white 0.6, clock icon, a11y "History, %d chats") opening a sheet: title "History", "Done", 2 column grid, bottom search field, no match state. Entry tile: folder 11 mono, title 15 semibold 5 lines, relative time. Long press shows a preview 360x480: title 15 semibold, folder 11 mono white 0.5, divider, read only transcript, else "Loading the conversation" / "Nothing said yet", using `peekResumable` and `resumablePeek` (events indexed from 1). Conversations maybe open stay under "Active on your Mac" as tiles with confirm "This conversation may be open on your Mac" / "It was written to a moment ago. If a terminal still has it open, both would add to the same conversation." / "Continue here anyway". Empty text: "No Claude conversations found on your Mac. Chats from your Desktop, Documents or Downloads only show up once Peering is allowed there: on the Mac, open System Settings, Privacy & Security, Files and Folders."
(b) IT/TerminalHubScreen+History.swift, apple/Peering/History/HistoryFolderSheet.swift, IA/Hub/ResumableChatPeek.swift, IA/Hub/AgentChatPeek.swift
(c) AA/HistoryCard.kt (replace), AA/HubList.kt, AS events
(d) history selection and search filter; peek event handling.
(e) folder, search, peek and resume work against a Mac.

### [ ] C18. Agents page order and states
Partial: order, pull to refresh and empty text done; the guide is still the inline card, not opened from "?" after 700 ms.
(a) Order: large title, To review, chats, Active on your Mac, notice ("No supported agents were found on this Mac. Install one and it will show up here."), history, routines entry last (top 20). Placeholder until first answers settle; pull to refresh; guide opens from "?" and once automatically after 700 ms; add button opens agent cards with working and waiting counts, "Never used" or "Last used %@". To review shows a placeholder while asking and rises in (spring 0.5/0.78). Tab bar and hub shell belong to the hub or terminal area.
(b) IT/TerminalHubScreen+Pages.swift, IT/TerminalHubScreen+Agents.swift, IA/Review/AgentToReviewCard.swift
(c) AA/HubList.kt, AA/HubScreen.kt, AA/AgentPicker.kt, AA/review/ToReviewCard.kt
(d) section order and placeholder rule.
(e) same order as iOS.

### Changes, review, GitHub

### [x] C19. Review filters and search (logic then UI)
Built and unit tested on android-agents; not seen on an emulator or against a computer.
(a) Filter: hide paths with a component starting "." (default on), untracked (default on), kinds modified/added/deleted/untracked, only agent edited (Changes screen only), hidden patterns (case insensitive substring). Persisted and shared by To review and Changes. Search narrows without changing pending counts. Sheet "Filters": card "Show" ("Hide hidden folders", "Untracked files", "Only files this agent edited"), "Kinds of change" chips, "Hide paths containing" (footer "For example .skills or node_modules. Matching ignores case.", field "Part of a path"), note "These filters are shared with To review and every chat's Changes.", "Reset" when not default, "Done". Hidden count row opens the sheet.
(b) KIT/AgentReviewFilter.swift, IA/Review/AgentReviewFilterSheet.swift
(c) new AS/changes/ReviewFilter.kt, AS/changes/ReviewQueue.kt, new AA/review/FilterSheet.kt
(d) every rule, persistence decoding with missing fields.
(e) counts on the card respect filters.

### [x] C20. Changes screen (depends C19)
Built and unit tested on android-agents; not seen on an emulator or against a computer.
(a) Summary card ("%d changed files" or "No changes", +/- counts, message, "This project is large, so only part of it is listed."), chips "Changed" / "All files" (folder tree with changed counts, unchanged dimmed, search expands all), rows with agent sparkle, comment count, counts, M/A/D/U. Bottom bar: filters button, "Search files" with "Clear search", GitHub button when a repository (C22); send bar "Send %d comments to the agent" blue capsule h48. Edits from the transcript are merged into the list. Empty texts "No files match.", "Everything that changed is hidden by filters.", "Nothing has changed in this folder yet.", "Asking your Mac".
(b) IA/Changes/AgentChangesScreen.swift, IA/Changes/AgentChangesScreen+Rows.swift, IA/Changes/AgentChangesBottomBar.swift
(c) AA/changes/ChangesScreen.kt, AA/changes/ChangesPresenter.kt, AS/changes/AgentChangesState.kt
(d) tree rows, merge of transcript edits, empty message choice.
(e) matches iOS.

### [ ] C21. To review selection, reject, send all (depends C19)
Partial: no "computer is not reachable" group note, no short "Reject" label on narrow screens.
(a) Per file checkbox, "Select all"/"Clear", summary "N files" with counts, filters and search bottom bar, refresh in top bar, mark reviewed toggle in the file screen. Selecting swaps the search bar for: X (a11y "Clear selection"), "%d selected", "Send back to fix" ("Reject" if narrow, danger), "Reviewed" (blue). Reject sheet: title "Send back to fix", field "Why are you rejecting?" (4 to 10 lines), summary "N files to <chat>", "Cancel", "Send back N files". One prompt per chat per KIT rules (file list cap 16 KiB, reason 2000 chars, total 60 KiB; exact strings in the source). "Send all issues (%d)" with confirm "Send issues to the chats?" / "Send %d comments" / lines "%d to <chat>". Group header "Send %d". Notes "Not checked yet", "Asking your Mac", "Your Mac is not reachable. This is the last list it gave." (group at 0.55 opacity). Empty "Nothing is waiting for review."
(b) IA/Review/AgentReviewScreen.swift, +Rows.swift, +Selection.swift, AgentReviewBottomBar.swift, AgentReviewRejectSheet.swift, KIT/AgentReviewRejection.swift, KIT/AgentReviewSendPlan.swift
(c) AA/review/ReviewScreen.kt, AA/review/ReviewInbox.kt, new AS/changes files
(d) rejection prompt and limits, send plan.
(e) prompts identical to iOS for the same input.

### [x] C22. GitHub sheet (depends C20)
Built and unit tested on android-agents; not seen on an emulator or against a computer.
(a) Title "GitHub", Close, Refresh; cards radius 24, fill white 0.07, padding 16, spacing 12; outer spacing 14, padding 16/8/28; spinner until loaded. Result card "Done" or "That did not happen" with mono 12 selectable message; problem card. PR card: "#N title" 15 semibold (opens https only), status joined " · " in order "Merged"/"Closed"/"Draft"/"Has conflicts", "%d checks failing", "%d checks running", "All checks passed", "Approved"/"Changes requested", else "Open". Merge picker "Squash"/"Merge"/"Rebase" (default squash) and "Merge" only when OPEN, not draft, MERGEABLE. No PR: "No pull request for %@ yet." or "No pull request yet." and "Open a pull request" (draft false). "Workflow runs" rows with success/failed/running/other icons; "Re-run failed" for completed failure, cancelled, timed_out, startup_failure. Confirm "Merge #%d (%@)?", "Open a pull request from this branch's commits?", "Re-run the failed jobs?" with "Merge", "Open pull request", "Re-run"; then device authentication when available, reason "Confirm this GitHub action on your Mac."; one action at a time. Uses `github` / `githubAction`, events `github` / `githubResult`. Entry: round "GitHub" button in Changes bottom bar.
(b) IA/GitHub/AgentGitHubSheet.swift, IA/Session/MacSession+AgentGitHub.swift, KIT/AgentGitHubOffer.swift
(c) new AS/github/, new AA/github/, AA/changes/ChangesScreen.kt
(d) offer and tone rules, busy and result state.
(e) all card states shown; no action sent without confirm and authentication.

## Undecidable from code
1. Compose has no MeshGradient: proposed Canvas drawVertices over a subdivided, bilinearly or bezier interpolated grid (AGSL needs API 33, minSdk is 29). Exact match of iOS smoothing is not guaranteed.
2. iOS glass and material surfaces (tray, round buttons, review bottom blur): owner's earlier rule is same layout, Android native look. Confirm per surface if blur is wanted.
3. Guide text "The chip under the chat sets it..." is stale on iOS after the chips moved into the menu. Copy as is, or fix on both.
4. ChatBoardScreen ("All chats" across Macs) exists on iOS but no call site was found: do not port unless the owner says so.
5. Zoom transition and drag to reorder feel: platform equivalent (shared element) is a judgement call.
6. ChatTabStrip removal follows 1:1; confirm if the owner wants to keep it on tablets.
7. Whether an older Mac host without queue support needs a fallback: iOS has none, so Android gets none.

## Files and share

Paths: `F/` = android/app/src/main/kotlin/pl/dmq/peering/feature/files, `S/` = same root feature/share, `C/` = android/core/session/src/main/kotlin/pl/dmq/peering/session/files.
Rules for every item: all new user-visible strings go into android/app/src/main/res/values and the ten values-* folders, with translations copied from apple/Peering/Localizable.xcstrings where the same English key exists. The Android file list is one component for the Mac's Files tab, the Get file picker, the share sender, the terminal browser and SSH, so mode differences must be explicit flags, not global changes.

Already done (verify only, no work): listing, breadcrumbs, hidden-files switch, per-folder search, create/rename/delete dialogs with name suggestion, delete and run confirmations, pull to refresh, folder slide, slow-listing "waiting" state, long-press peek for files with the contents or card rule, text/markdown/image/PDF preview, wrap toggle, copy/share/download menu, document upload with multi select, download of files and zipped folders with MD5 check, received-file offer card stages, Android share target with staging.

### [x] F1. Folder arrangement model: order, direction, Today and Over 100 MB
Done on branch android-files; unit tests and assembleDebug pass; not verified: no emulator run (done criteria not seen).
(a) Replace `FileSort` with a pure `FolderArrangement(order, descending, modifiedToday, largeOnly)`. order is name, modified, size, kind; default name ascending. `largeThreshold = 100 * 1_000_000` bytes. Filters: Today keeps entries whose modified date is the same calendar day as now in the phone's zone (no date: excluded). Over 100 MB excludes folders and files under the threshold. Sorting: when order is name and not descending, keep the Mac's order untouched (only filtering applies). Otherwise folders first, then files, each group sorted ascending: name = locale aware natural compare (numbers by value, case insensitive, as localizedStandardCompare); modified = oldest first, undated last, ties by name; size = smallest first, ties by name, and folders under size order fall back to name; kind = lowercased extension, ties by name. Descending reverses the group, except for modified where dated entries are reversed and undated stay last. Note this changes current Android behaviour (size and modified are currently descending by default).
(b) apple/PeeringKit/Sources/PeeringKit/FolderArrangement.swift:1-91
(c) F/FileSort.kt (replace, or move the model to C/FolderArrangement.kt), F/FileListPresenter.kt, F/FileListUi.kt
(d) Port apple/PeeringKit/Tests/PeeringKitTests/FolderArrangementTests.swift one for one.
(e) Ported tests pass.

### [x] F2. Arrange row above the list, replacing the hidden long-press sort menu
Done on branch android-files; unit tests and assembleDebug pass; not verified: no emulator run (done criteria not seen).
(a) First scrolling content of the list, under the title/search, shown only when the listing has at least one entry. Row, horizontal padding 16, spacing 8: chip "Today" (clock icon), chip "Over 100 MB" (external drive icon), flexible space, sort button. Chip: 13sp semibold icon+label, horizontal padding 12, height 32, capsule; off = ink 75% on white 7%; on = accent text on accent 18%; press scale 0.96; selected semantics. Sort button: up/down arrows 13sp semibold, 40x32 capsule, white 7%; glyph ink 75% when name ascending, else accent; content description "Sort". Menu: single-choice "Name", "Date modified", "Size", "Kind", divider, single-choice "Ascending", "Descending". State changes animate 150 ms ease out. The two chips reset when the folder path changes (order and direction stay), as does the search text. Remove the long press on the eye switch and the SortMenu there, including its Refresh item (pull to refresh covers it).
(b) apple/Peering/Files/FileBrowserPanel+Arrange.swift:1-54; FileBrowserPanel+List.swift:36-43; FileBrowserPanel.swift (`.onChange(of: path)` near the end)
(c) F/FileList.kt, F/FilesBottomBar.kt, F/FileListPresenter.kt, strings
(d) Presenter test: path change clears both chips and query and keeps order.
(e) Chips and menu visible and working in the emulator on a connected Mac.

### [x] F3. Search matching and empty states
Done on branch android-files; unit tests and assembleDebug pass; not verified: no emulator run (done criteria not seen).
(a) Search is case and diacritic insensitive on the trimmed query. A row shows when it passes hidden rule (leading dot), query, and arrangement. Messages, in this priority: listing has no entries: "This folder is empty."; filtering by text: "Nothing in this folder matches “<q>”." plus, when hidden files are off, nothing visible and hidden entries match the query, the detail "One hidden file matches. Show hidden files to see it." or "<n> hidden files match. Show hidden files to see them."; chips on: "Nothing in this folder fits the filters above."; otherwise "Everything in this folder is hidden." A text filter that matches nothing is shown even while a refresh is loading. The arrange row and search stay visible in every state. State block: icon 22 light (magnifying glass for filtering, folder otherwise), subheadline secondary, min height 280, side padding 32.
(b) FileBrowserPanel+List.swift:64-95, 219-245; FileBrowserPanel+States.swift
(c) F/FileListPresenter.kt (`derive`), F/FileListStates.kt, F/FileListUi.kt
(d) Presenter tests for each of the four messages and both hidden hints; "cafe" matches "Café".
(e) Tests pass.

### [x] F4. Plain mode for the Mac's Files (not terminal, not SSH)
Done on branch android-files; unit tests and assembleDebug pass; not verified: no emulator run (done criteria not seen).
(a) The Mac Files tab, Get file picker and share sender use plain mode (no developer detail): no permission bits, no ".." row, no breadcrumb strip, no location line, no run, no "put path". Row second line: symlink "Alias"; folder = medium date, or "Folder" if none; file = size ("Empty" for 0 bytes) then " · " then medium date. Row icons by kind: folder (filled, accent), image, film, music note, zip, code brackets, document, terminal (executable with unknown extension), plain file; every non-folder tint ink 60%. Extension groups exactly as FileKind (image png jpg jpeg gif heic webp svg tiff bmp ico; video mov mp4 m4v avi mkv webm; audio mp3 m4a wav aac flac aiff; archive zip tar gz tgz bz2 xz 7z rar dmg; code swift js ts tsx jsx py rb go rs c h m cpp java kt sh zsh json yml yaml toml html css xml sql php; document txt md pdf rtf doc docx pages csv xlsx numbers key pptx log). Same symbol and tint in the peek card. Terminal and SSH browsers keep technical mode (mode bits, breadcrumbs, "..", "Up one level") and also get the folder accent tint.
(b) apple/Peering/Files/MacFilesScreen.swift:100-155; FileBrowserPanel+Detail.swift; PeeringKit FileKind.swift, FileEntrySummary.swift; FileKind+Symbol.swift; FileEntryRow.swift
(c) F/FileRowDetail.kt, F/FileGlyph.kt, F/FileEntryRow.kt, F/FilesRoute.kt (mode parameter), android/app/.../ui/nav/SessionRoutes.kt
(d) Tests for the plain second line (alias, folder with and without date, empty file, normal file) and the kind table.
(e) Mac Files tab shows no permission strings; SSH files still does.

### [x] F5. Plain mode navigation: home floor, titles, remembered folder
Done on branch android-files; unit tests and assembleDebug pass; not verified: no emulator run (done criteria not seen).
(a) Floor = "/Users/<name>" when the shown path starts with /Users/<name>; nothing above it is offered (no up, back leaves the browser). Title of a folder: "Home" at the floor, "/" for root, else the last component. In the hub Files tab: large title (display face 34, tracking -0.8, one line, middle ellipsis) as first scrolling item, with a 36 circle chevron back button to its left when there is a parent above ("Back to <parent title>"); then the search capsule (field with eye switch) directly under the title, then the arrange row, then rows; nothing floats at the bottom; 96 bottom clearance for the dock. Get file and share sheet pages: centred headline title with a caption2 trail of up to 3 ancestors joined by " › " ("Home" for the floor, none at the floor), chevron back to parent, "Done" top right, tapping the title opens a menu of ancestors (nearest first, down to the floor), search bar pinned at the bottom. Remember the last listed folder per Mac host name (only absolute paths); a fresh browser for that Mac opens there; if that listing fails, forget it and list home.
(b) MacFilesScreen.swift:35-100, 185-230; FolderTopBar.swift; FolderBackButton.swift; Terminal/HubLargeTitle.swift:1-49; MacFilePicker.swift; Files/FolderBrowserBar.swift:116-150 (ancestors menu); PeeringKit AgentFolderHistory.swift:58-63 (userHome), FolderMemory.swift; Session/SessionModel+FileBrowser.swift:30-45
(c) F/FilesPanes.kt, F/FilesTopBars.kt, F/FilesBottomBar.kt, F/FileListPresenter.kt, C/FilePath.kt (home floor), C/DirectoryModel.kt, new small store for the remembered folder
(d) Tests: userHome, title, trail, floor blocks up, remembered folder restore and fallback.
(e) Reopening Files on the same Mac lands in the last folder; back at Home leaves.

### [x] F6. Add menu, photos and videos, send into a folder, folder upload
Done on branch android-files; unit tests and assembleDebug pass; not verified: no emulator run (done criteria not seen). Folder sending is its own "Folder" menu item (Android's file picker cannot pick a folder); the hub add button floats bottom right.
(a) In the hub Files tab the header "+" (label "Add to this folder") opens a menu: "New Folder", "New File", divider, "Files", "Photos & Videos". Remove the bottom bar new and send buttons there. Elsewhere (terminal, SSH, pushed pages) keep the bottom bar: "+" (New Folder, New File) left, search, send button right whose menu is "Files" and "Photos & Videos" (content description "Send a file or a folder here"). The send button also shows in the Get file picker (iOS passes upload there; new is hidden). "Photos & Videos" uses the system photo picker, multiple, images and videos, and uploads copies under their original names. Long press on a folder offers "Upload here" and "Upload photos here", which send into that folder. Sending a whole folder: iOS's file importer accepts folders; Android needs OpenDocumentTree and a recursive upload creating folders, progress line "Sending <sent> of <total>… <name>", ending "Sent <n> of <total>." or "Sent <n> of <total>. Could not send a, b, c and <k> more." (at most 3 names).
(b) Terminal/TerminalHubScreen+Bar.swift:95-110; FileBrowserPanel+Header.swift:36-105; FileBrowserPanel+Menu.swift:15-27; FilesCommand.swift; PhotoUploadPicker.swift; Terminal/MacSession+FolderUpload.swift:57-215; PeeringKit FolderUpload.swift:74-88
(c) F/FilesRoute.kt, F/FilesBottomBar.kt, F/FilePeekDialog.kt (folder menu), C/UploadPlan.kt, C/FileUpload.kt, android/app/.../ui/nav/SessionHub.kt, ui/wiring/SessionFileBrowsing.kt
(d) Tests: upload into a chosen folder uses that folder; folder walk plan order, partial failure summary line.
(e) A photo, a video and a nested folder arrive on the Mac.

### [x] F7. Long-press menu and inline run
Done on branch android-files; unit tests and assembleDebug pass; not verified: no emulator run (done criteria not seen).
(a) Menu order: "Download" or "Download as zip", then for folders "Upload here", "Upload photos here", then "Rename", "Delete" (danger colour on text and icon), then in shell mode "Put path in command line". Files show the peek above the menu (340x420; text first 4000 characters 11sp monospaced, padding 14); folders show the menu only, no card. Delete dialog: non-empty folder title "Delete “<name>” and everything in it?" button "Delete All", else "Delete “<name>”?" / "Delete"; message "The folder and everything inside it will go." or "The file will go." followed by, for the Mac, "It can be put back from the Trash on your Mac." and for SSH "This cannot be undone." (verify existing Android strings match). In technical shell mode an executable row also has a trailing 32 circle play button (accent glyph on accent 14%, label "Run <name>") opening "Run this file?" with message "<path>\n\nIt will run with your permissions on the machine this folder is on."
(b) FileBrowserPanel+Menu.swift; MacFilePeek.swift:16-90; FileBrowserPanel.swift (run and delete dialogs); FileBrowserPanel+Header.swift:8-30; FileBrowserPanel+List.swift:142-170
(c) F/FilePeekDialog.kt, F/FilePeek.kt, F/FileEntryRow.kt, F/FileDialogs.kt, F/FileListPresenter.kt
(d) Presenter tests: folder menu has upload items and no peek; recursive delete wording.
(e) Behaviour seen in emulator.

### [x] F8. Preview page: edit and save text, status line, retry
Done on branch android-files; unit tests and assembleDebug pass; not verified: no emulator run (done criteria not seen).
(a) For a complete, untruncated text file a pencil button ("Edit this file") opens a plain monospaced editor (no autocorrect, no smart quotes or dashes) with "Cancel" and "Save"/"Saving…" (Save enabled only with changes and not saving) in the top bar and a "Done" key above the keyboard. Save writes the text to the same path; a failure shows a caution banner above the editor and keeps the text. Truncated files cannot be edited or downloaded as whole. Status line at bottom centre: "<size read>" or "Showing the first <read> of <total>", plus " · <relative modified>" when the folder listing knows it. Empty file: "This file is empty." Too large picture: "This picture is <size>, which is more than a preview can carry." (PDF variant). A preview not complete after 8 s is requested again, at most 3 attempts, and again after reconnect.
(b) FilePreviewPanel.swift:1-298; FilePreviewPanel+Toolbar.swift; MacFilePreviewScreen.swift:18-70; PreviewSaveMenu.swift
(c) F/FilePreviewPresenter.kt, F/Preview.kt, F/TextPreview.kt, F/FilesPreviewBar.kt, F/FilePreviewUi.kt, C/FilePreview.kt, C/FileBrowser.kt (write of edited text via existing beginWrite/writeChunk)
(d) Tests: canEdit rules; save sends the new bytes with md5; failure keeps edit; retry stops at 3 and on failure.
(e) Edit a text file in the emulator and see the change on the Mac.

### [x] F9. Video preview
Done on branch android-files; unit tests and assembleDebug pass; not verified: no emulator run (done criteria not seen). SessionPlayback (fetch, cancel, copy to Download) has no unit test.
(a) Preview kind video plays inline: download the whole file by range to a cache file (not offered to share), show a small spinner with the download progress line, or "Loading <size>…" before it, then a system video player. Closing the preview cancels only this inline download. A later "Download" of the same file copies the cached one.
(b) RemoteVideoView.swift; Terminal/MacSession+FileDownload.swift:27-60; FilePreviewPanel.swift (`preview.kind == .video` branch)
(c) F/Preview.kt, F/FilePreviewUi.kt, F/FilesPreviewBar.kt or new F/VideoPreview.kt, F/PreviewDownload.kt, C/FileTransfer.kt. Adding a player library (Media3) needs a decision; the framework VideoView needs none and is the default.
(d) Tests: inline download not offered as finished download; cancel only cancels inline.
(e) An mp4 from the Mac plays.

### [x] F10. Transfer toast over every screen
Done on branch android-files; unit tests and assembleDebug pass; not verified: no emulator run (done criteria not seen). The SSH file list keeps its own toast, since no live session owns its transfers.
(a) One toast for the session's active transfer (download first, then upload), drawn above every screen, sheet and dialog-free overlay (remote, hub, terminal, chat), top, side padding 12, top 6, radius 24, backdrop 97% with a white 14% border, slides from the top. Contents: small spinner; line 1 footnote semibold, one line, middle ellipsis: "Downloading “<name>”, <p>%", "Downloading “<name>”…", "The Mac is zipping “<name>”…", "Sending “<name>”…", or the folder line from F6; line 2 caption white 60% "Keep Peering open until this finishes."; "Cancel" at the right. Only the card takes touches. Leaves about 500 ms after the last transfer ends. Remove the list-only toast.
(b) Files/TransferToastView.swift; Files/TransferToastState.swift; Terminal/MacSession+FileDownload.swift:68-80; MacSession+FolderUpload.swift:204-210; App/PeeringApp.swift:92-94
(c) F/TransferToast.kt, F/FilesPanes.kt, android/app/.../ui/nav (root host, next to SharedFilesHost.kt), C/FileBrowserState.kt
(d) Extend the `ActiveTransfer.of` tests with names and zipping.
(e) Start a download, leave Files, the toast stays and Cancel works.

### [x] F11. Received file card everywhere and matching layout
Done on branch android-files; unit tests and assembleDebug pass; not verified: no emulator run (done criteria not seen).
(a) The card shows at the top of whatever screen is showing (not only the remote screen), padding 12 sides 6 top, sliding from the top (fade with reduced motion), success haptic per new offer. Radius 28, inner padding 10, backdrop 97%, white 14% border, shadow black 50% radius 20 y 10. Header: 38 circle white 10% with folder or document icon 15; title "<Mac> sent a file|a folder" (fallback "Your Mac") 14.5 semibold one line; detail 12.5 up to 3 lines, danger colour when failed: "“name” · <size>", "“name”, zipped when you save it", the download progress line (fallback "Fetching “name”…"), the failure, or "“name” is on this iPhone." worded "on this phone" for Android. Buttons 42 high capsules as now (Not now/Save, Cancel, Close/Try again, Done). When saved, the share sheet opens; closing it ends the offer and shows the next. A download for an accepted offer must not also trigger the Files screen's own save prompt.
(b) Files/ReceivedFileCard.swift; Files/SessionModel+ReceivedFiles.swift; DownloadShareSheet.swift (guard)
(c) F/ReceivedFileCard.kt, F/ReceivedFilePresenter.kt, android/app/.../ui/nav/RemoteWithCover.kt and root nav host, res strings_received.xml
(d) Test: detail string per stage; offer download does not raise the browser's share.
(e) Send a file from the Mac while on the Files and chat screens; card appears on each.

### [x] F12. Send shared files sheet
Done on branch android-files; unit tests and assembleDebug pass; not verified: no emulator run (done criteria not seen).
(a) Once files wait and a session is ready, present the Mac's folders (plain mode, F4 and F5) as a sheet with drag handle; the primary action is the blue text action top right of every folder page: "Send <n> here" (enabled when a folder is listed), "Sending…" (disabled), then "Done". The sheet closes by itself when the upload ends. Dismissing discards the staged files. A share received with no live session reconnects to the last Mac. Staged copies not sent expire after 24 hours (Android sweeps at 1 hour) and at most 50 items are taken per share (Android: 100). Directories and failures keep the current Android messages. Keep the current waiting banner (Android has no other way to show a pending share).
(b) Files/SendToMacSheet.swift; DestinationAction.swift; MacFilePicker.swift; SharedInbox.swift; SharedUploads.swift; PeeringShare/ShareViewController.swift:80-95; App/URLCommandRouter.swift:108-113; App/PeeringApp.swift:148-156
(c) S/SendSharedScreen.kt, S/SharedFiles.kt, S/SharedUploads.kt, android/app/.../ui/nav/SharedFilesHost.kt, F/FilesTopBars.kt (destination action)
(d) Update limit and sweep tests; action label per state.
(e) Share two photos from the emulator gallery, pick a folder, they arrive and the sheet closes.

### Undecidable from code (files)
1. Android extras with no iOS counterpart: multi-select with selection bar (select all, multi delete), peek "Open"/"Select", preview "Save to Photos", folder waiting banner for shares, two-pane wide layout. "1:1" could mean remove them; default: keep, ask the user.
2. iOS "Save to Files" versus Android "Download" wording and system picker: keep Android's.
3. Whether iOS actually lets the user pick a folder in its file importer on a phone (the label says "file or folder"); F6 folder upload assumes yes.
4. Video player library choice (F9).
