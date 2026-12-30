# Fix plan: iPhone app and Mac host architecture

Written 2026-12-27 from the architecture review of `apple/Peering`, `apple/PeeringHost`, `apple/RemoteCore` and
`apple/PeeringKit`. Paths below are relative to `apple/`. Nothing here is committed.

Status marks: `[ ]` open, `[~]` dispatched and in progress, `[x]` done and verified, `[?]` waits on a decision.

## How the work is run

* At most three agents at a time, each on its own folder, because another session edits `apple/Peering` in the same tree.
* An agent touches only the files its task names. No `git add`, `commit`, `stash`, `reset` or `checkout`.
* A bug fix starts with the test that would have caught it wherever a test path exists (`swift test` in the package).
  Where none exists (host glue), the agent says so and verifies by build.
* Wire rules hold: no change to `ProtocolInfo.version`, the ALPN, or an existing field. New fields are optional.
* After each wave: `apple/Tools/check.sh` once, by the lead session, and a report of what was not verified.

## Decisions needed before some items can start

* [x] D1. Decided 2026-12-27: after wave 1 run the queued bug batches, then host structure (wave 3). Client structure
  (wave 2) waits until the other session's `Remote` and `Session` changes are committed, and that session is told first.
* [x] D2. Decided 2026-12-27: decide at mouse up. A Command click is posted when the pointer did not travel, a window
  move starts only on a drag. No wire change.
* [x] D3. Decided 2026-12-27 (best UX): the share extension keeps opening the app after a share. C10 is closed as
  "keep". Revisit only if App Review objects or an iOS update breaks the call.
* [x] D4. Approved 2026-12-27: delete `CursorOverlay` (4 files, 751 lines), `QuicSpike` and the client-side legacy
  transports. Not yet asked: `MacroRecorder`, test-only `QuicEndpoint.listen`.
* [x] D5. Approved 2026-12-27: add a `PeeringHostTests` target.
* [?] D6. Private key handling for QUIC: correct the comment and build the configuration once, or move signing behind
  BoringSSL private key hooks so the key stays in the Keychain.
* [x] D8. Decided 2026-12-27 (best UX): Stop ends running agent turns and routines; chats come back idle on Start.
  Work that keeps running on a stopped host could not be seen or stopped from the phone.
* [x] D9. Decided 2026-12-27 (best UX): launch clears the stored agent chats, so widgets never show a chat as working
  after a crash. A card pushed later falls back to the Mac's name until the app reconnects.
* [?] D7. Vendor licence position for `Peering/Vendor/SwiftPieces` if the repository is public.

* [x] D10 (picked for best UX, 2026-12-27; say if any is wrong). A connection the person opened that fails before
  it is ready is not retried on its own. A terminal failure on a redial (pin, version, host id, another device)
  stops at once. The comeback watch's dials are quiet: the screen does not return to Reconnecting for each one. The
  Live Activity says reconnecting for the whole run of redials. A given-up Mac that had been ready is dialled once
  more when the app returns to the front.

* [?] D11. Found by X1: the build that cleared App Review around 2026-10-10 was protocol 20 over TLS on TCP, and the
  host now requires 21, so that build already cannot connect and is told to update. Whether the host's legacy side
  (TCP listener, video connection, relay tunnel, datagram lane) can go depends on Android's TLS on TCP fallback
  (`AGENTS.md:643`) and on any protocol 21 phone from before QUIC. Owner decision.

## Wave 1: contained bug fixes (done; full `check.sh` passed on 2026-12-27 after it)

### Host, batch A

* [x] H1. A listener that fails after start leaves the host unrestartable. `Network/HostServer.swift:122`,
  `HostModel+Events.swift:22` and `:127`, `HostModel+Lifecycle.swift:15`. Every exit path clears `server` and
  `coordinator`, and a failure while listening is shown as status.
* [x] H2 (minimal shape: cycle broken, scheduler stopped with the server, agent CLIs end on Stop). Stop then Start leaks an agent manager whose routines keep firing. `Network/HostServer.swift:36` and `:182`,
  `Agent/Routines/AgentRoutineScheduler.swift:16`. Break the retain cycle, give the scheduler a `stop()`, and keep one
  manager and scheduler for the app's life.
* [x] H3. Quit does not release held input or restore brightness. `HostModel+Termination.swift:7` against
  `HostModel+Lifecycle.swift:58`.
* [x] H4. Held input can flush after `releaseAll()`. `Input/OffDesktopInputGate.swift:46`. `releaseAll` resets the
  gate first, and check-then-hold becomes one critical section.
* [x] H6. `CapturePipeline.engine` and `statistics` read `runningEngine` without the lock its writers hold.
  `Capture/CapturePipeline.swift:95` and `:143`.
* [x] H8. Closing an agent chat may never signal its process group (weak self in the escalation), and a write to a
  dead CLI can raise SIGPIPE. `Agent/Process/AgentProcess.swift:82`.

### Host, batches B and C (done)

* [x] H5. `pmset disablesleep` ownership marker: write it before the change, write it on the schedule path, restore
  before the log drain at quit. `SleepPrevention/HostModel+KeepAwakeSchedule.swift:50`,
  `SleepPrevention/HostModel+LidCloseSleep.swift:25`.
* [x] H7. `HostSession` send helpers are entered off the server queue and can flip handshake state there.
  `Network/HostSession+Sending.swift:76`. Hop to the connection queue; pass `PeerConnection` callbacks through `init`.
* [x] H9. A terminal paused by back pressure is never unpaused when its client disconnects.
  `Terminal/TerminalSessionManager+Shells.swift:134`.
* [x] H10. `VirtualDisplay.isAvailable` checks classes, not selectors. `Display/VirtualDisplay.swift:37`.
* [x] H11. QUIC listener falls back to a random port silently, and a `server.start()` failure is reported as
  "start terminal hooks". `Network/HostServer.swift:145`, `HostModel+Wiring.swift:197`.
* [x] H12. Three send-then-close strategies. `Network/HostSession+Pairing.swift:121`,
  `Network/HostSession+Sending.swift:90`, `Network/HostSession.swift:248`. One `sendThenClose`.
* [x] H13. `LargerTextWhileStreaming` clears its record before applying the restore.
  `Display/LargerTextWhileStreaming.swift:79`.
* [x] H14. `AgentEnvironment` waits for exit before reading the pipe, so long output reads as "not installed".
  `Agent/Process/AgentEnvironment.swift:86`.
* [x] H15. Command plus left click is never posted. `Input/InputInjector.swift:124`. Decide at mouse up (D2).
* [x] H16. Delete `CursorOverlay` and `QuicSpike` (D4).
* [x] H17 (b fixed; a: a waiting listener is now logged and shown, but Start still does nothing while it waits, needs a view change). Same class as H1: a listener stuck in `.waiting` leaves Start dead, and the catch in `startListening`
  drops the server without the rest of `stop()`.
* [x] H18 (c was not a bug: TCP closes with the process, only QUIC needs the explicit close). Found while fixing batch A: events from an old server are applied without checking the sender; `stop()`
  does not clear `connectedClients`; an asynchronous listener failure is not sent to Analytics;
  `closeConnectionsForQuit()` closes only QUIC connections; quit does not stop agent CLIs explicitly.
* [x] H19. Found in batch B: back pressure changes can arrive out of order; a pause from one of a phone's two
  connections is never lifted when that one dies; a late release after `releaseAll` is posted with no press.
* [ ] H20a. Follow-ups from batch B: the phone's developer QUIC probe row (`Peering/Settings/QuicProbeRow.swift`)
  and `QuicEchoServer` in RemoteCore have no Mac end now that `QuicSpike` is gone; `AGENTS.md` lines 616 to 618 and
  `docs/reviews/windows-feature-parity.md:123` mention the deleted code; `PressTravel` belongs in PeeringKit with
  tests.
* [x] H20b. Done with H35: terminal shells are terminated at quit, the sleep restore runs before anything that
  waits, `releaseAll` posts key-ups for plain keys, a repeated key-down keeps the first press's modifiers, the two
  stale bits.
* [x] H20c. `SleepDisabledClaim`, `LargerTextRestore`, `PressTravel`, the gate's hold queue, the injector's held
  state and the pause-lifting rule are tested in PeeringKit; `HostEvent.outlivesItsServer` in `Tools/HostTests`.
* [ ] H20d. Still open: a schedule turn-on in flight at quit can land after the restore; with two connections the
  terminal and agent sink is whichever asked last; a newer file search does not cancel the older `mdfind`; existing
  tests leave empty plists in `~/Library/Preferences` (about 12,000); `PeeringKitTests/SharedSources` and
  `Tools/HostTests` are two ways to compile host sources in tests; AGENTS.md does not mention HostTests.
* [x] H20e. Left by H20 and H21, dispatched with H23: a coordinator failure after Stop shows as failed with nothing
  up; commands from an old server's sessions carry no generation; `agentSleepAssertionID`, `onJoystickSettled`
  and `offDesktopGate` are on no teardown list; larger text is marked on at connect, not where it is applied.
* [ ] H20f. Left by H20 and H21, open: input can arrive before the main actor has seen the connect, so a quit in
  that window skips the held-input release; at quit held input and privacy still wait behind the QUIC close;
  AGENTS.md has no note on the listening machine or the effect registry.

### RemoteCore, batch A

* [x] H20g (`ServerInputGate`; `HostListening.Input.problem` removed as dead). Still open from it: a stopped coordinator's `onInputTransform` and `onGeometry` carry no generation; nothing in the host reads the session list (store may be dead weight); the privacy display watch now really runs (its guard was inverted since the rename), never tried on hardware. Left by H23, dispatched with its second half: plain input from a stopped server's session carries no
  generation, so a key down landing after the Stop release stays held; a late clipboard push from a stopped server
  still writes the pasteboard; a phone's stream preferences are given back at Stop only by a late callback, which can
  reset the next session's choice on a fast Stop and Start; `HostListening.Input.problem` has no host caller.
* [x] R1. The unauthenticated `ServerHello` is emitted before the pin check. `ClientSession+Handshake.swift:64`.
  Emit `.host` only after the pin matches or pairing begins; ignore `directCandidates` until ready if nothing needs
  them earlier.
* [x] R2. `becomeReady()` sets `.ready` without checking the current state or attempt.
  `ClientSession+Commands.swift:9`. A torn-down session must not come back as ready.
* [x] R3. `fail()` and `disconnect()` are two teardown lists that disagree. `ClientSession+Teardown.swift:31` and
  `:89`. One locked teardown both call.
* [x] R5. `send(_:completion:)` skips the payload size guard, and a framing error leaves the outgoing decoder stuck
  while reporting success. `ClientConnection+Send.swift:35`, `Quic/QuicFrameLink.swift:205`.
* [ ] R6 (not applied: the host sends megabyte frames on the control stream right behind its hello, and the client decodes a whole read before delivering any frame, so a cap lifted at ready closes the link; needs frame-at-a-time decoding first, see R32). A dialling client accepts 16 MiB frames before the server is authenticated. `Quic/QuicFrameLink.swift:128`.
  Cap until ready, as the host does.

### RemoteCore, batch B (done)

* [x] R4. QUIC callback properties are assigned off-queue after the queue has started reading them.
  `Quic/QuicEndpoint.swift:39`, `Quic/QuicListener.swift:38`, `Quic/QuicFrameLink.swift:155`.
* [x] R7. Untracked tasks from a finished attempt can act on the next state; `Task.cancel()` under the lock.
  `ClientSession+Liveness.swift:101`, `ClientSession+CarryOver.swift`, `ClientSession+HandshakeDeadline.swift`.
* [x] R8. `clipboardFrameID` and `ClientConnection.observed` written without the lock.
  `ClientSession+Commands.swift:247`, `ClientConnection.swift:90`.
* [x] R9. QUIC close reason: idle timeout, local close and peer close all read "The Mac closed the connection".
  `ClientConnection+Quic.swift`.
* [x] R10. A version bump fails on ALPN before any hello, so the mismatch message never shows. Map the ALPN failure
  to a version-mismatch cause. The ALPN itself does not change.
* [x] R11. The comment "the private key never leaves the keychain" is false. `SelfSignedIdentity.swift:7`,
  `Quic/QuicConfiguration.swift:32`. Waits on D6 for anything beyond the comment.
* [x] R12. Found in batch A: the state is set to awaiting the hello after the hello is sent; `fail()` after a
  `disconnect()` still reports a failure; `handleDirectCandidates` checks ready and writes in two steps.
* [x] R13. Found in batch A, not dispatched: `_serverHello`, `_serverKey`, `_catalog`, `pairingTranscript` and
  `sentCandidates` survive between attempts on a reused session (goes away with R30); `relayProxy` is never
  assigned; the client drops preview requests over 64 KiB while the host accepts 512 KiB; `handleServerReveal` and
  `handleReady` are over 40 lines.
* [x] R14. Found in batch B, not dispatched: a refused hello leaks one link on the Mac (`QuicListener.take` never
  calls `closed()` on it); a peer's close is reported only after quiche's 3 s drain; `controlClosed(.cancelled)`
  emits `.disconnected` twice; two `fail` callers pass no attempt; `startQuicDirectPath` installs its mover with no
  attempt check; `EntryBox` is `@unchecked Sendable` with no line saying what guards it; the host should pass
  `QuicListener.Handlers` at init and drop its four late assignments (`HostServer.swift` lines 154 to 178).

### iPhone client, batch A

* [x] C1. Navigating a file browser drops an in-flight folder upload silently.
  `Peering/Terminal/MacSession+FileBrowsing.swift:23`, `Peering/Terminal/MacSession+FolderUpload.swift:131`.
* [x] C2. Renaming an agent chat does not persist and does not reach the hub card.
  `Peering/Agent/Session/SessionModel+AgentChat.swift:22`, `Peering/Agent/Session/MacSession+AgentEvents.swift:21`.
* [x] C3. `PeeringApprovals` is never reloaded and `PeeringMacStatus` only on a wallpaper change; shared widget
  state is not reset at launch. `Peering/Agent/Session/AgentWidgetPublisher.swift:53`,
  `Peering/Session/LiveActivityShutdown.swift:11`.
* [x] C4. Per-chat and per-browser dictionaries are not cleaned up when a chat closes or a browser is forgotten.
  `Peering/Agent/Session/MacSession+AgentEvents.swift:145`, `Peering/Terminal/MacSession+FileBrowsing.swift:195`.
* [x] C5. A git or GitHub busy flag is set even when nothing was sent. `Peering/Agent/Changes/MacSession+AgentChanges.swift:29`.

### iPhone client, batch B (done)

* [x] C6. `pendingTerminalDirectory` and `pendingRun` are single slots consumed by whichever `.created` arrives.
  `Peering/Terminal/MacSession+Terminal.swift:26`. A FIFO of pending intents until the wire carries a request id.
* [x] C7. `AgentApprovalNotifier` replaces the whole category set and drops one the notification service registered.
  `Peering/Agent/Notifications/AgentApprovalNotifier.swift:46`.
* [x] C8. The share extension copies items to `folder/lastPathComponent`, so two with one name lose the second.
  `PeeringShare/ShareViewController.swift:112`.
* [x] C9. `model.start()` runs before `storeManager.start()`, so a launch resume can dial before the purchase gate is
  armed. `Peering/App/PeeringApp.swift:127`.
* [x] C10. Share extension opening the app: kept as is (D3).
* [x] C11. Stuck states found in batch A: the share sheet stays on "Sending" after a stopped upload record
  (`Peering/Files/SendToMacSheet.swift:16`), a second folder upload during a run stalls both, and
  `agentRoutinesAwaiting` and `agentPicker.isLoading` are set before a send whose result is ignored.
* [x] C12. Remaining widget kind literals move to `PeeringWidgetKind`; the Macs widget reloads when chats change
  and the Agents widget when the wallpaper changes.
* [x] C13. Files: every folder change swaps the list in place with a 0.15 s fade, in the hub tab, the picker sheet,
  the stacked Files page and the terminal and SSH browsers; a file still pushes its preview. Asked for on
  2026-12-27, dispatched the same day.
* [x] C14 (fixed with the eight live session bugs S1 to S8 and stuck states T1 to T5; rules in `SessionResume+Guards.swift`). Found in batch B, not dispatched: `agentRoutinesAwaiting` is never cleared when the awaited failure
  arrives; a file change whose send fails keeps New and Upload disabled; a second single upload or an editor save
  overwrites the write in the air; a rename or delete during a folder run can stall the run; `SendToMacSheet`
  shows Done during the walk before a run starts; the share extension is silent when some items fail to stage; a
  grandfathering learned from `AppTransaction` is not persisted.
* [x] C15. Reported 2026-12-27: a zoomed picture cannot be dragged down to show the top of the Mac's screen; it
  springs back. Cause: under a sheet the lift cancels every downward drag and the pan limit ignores the cover and
  the top chrome (`PictureViewportMachine`). Dispatched.
* [x] C16. Reported 2026-12-27: one reconnect switches between two full-screen views. Fixed with one tested rule
  (`SessionCover`, plus `RelaunchCover` for the launch cover): a drop, a return from the background and a relaunch
  all show the Reconnecting screen; the 0.45 s grace on a quick return stays.
* [x] C17. (a5ae3bd8; upload target and the routine picker not seen at runtime) Left by the Files rework: two `MacFilePickerTests` look stale (a tapped file opens a preview, the tests
  expect a save); nothing pushes `TerminalFlowStep.files`, so the stacked Files page is unreachable; the agent
  folder pickers still push one page per folder; the `FolderTopBar` view is built nowhere; `wiki/DESIGN.md` has no
  row for the folder fade; the browser path is shared per Mac, so a screen under a sheet uploads to the sheet's
  last folder.
* [x] C18. (db8b1c37) Left by the reconnect fix: "Connecting again." reads oddly on a relaunch and the rows say "Reaching the
  Mac" where the connect screen says "Reaching your Mac" (needs copy, catalogs were off limits); the failure text
  on the Reconnecting screen is the raw phase message, not run through `HostWireText.localized`; the stale comment
  at `SessionSurface.swift:122`; `connectingTrigger` and `updateConnectingSequence` are names kept only to avoid
  editing that file.
* [ ] C19. Left by the zoom fix: Reset zoom under a sheet overshoots (older than the fix); `followPointer` and
  `followCaret` use `typingVisibleTop` sideways, where it is the bottom of the side capsule.
* [ ] C19a. Shims RemoteCore keeps only because the app still names them (left by X1): the empty
  `retryVideoAfterNetworkChange()` (`MacSession+Retry.swift:9`, `MacSession+Picture.swift:44`,
  `SessionModel+Discovery.swift:88`); `videoFallbackEnabled` (`SessionModel+Dial.swift:147, 169`,
  `DialRace.swift:133`); events `.pathLatency`, `.datagramCounts`, `.datagramLoss`, `.video(.transport)` that are
  never emitted (`MacSession+Events.swift:26 to 33`); `VideoDeliveryRecord.transport` and `.fellBack` in
  `Analytics+Connection.swift:66`; `FailureDiagnosis.detail`.
* [ ] C19b. Left by the live-bug batch: the share extension is silent when some items fail to stage or pass the
  limit of 50 (`PeeringShare/ShareViewController.swift:60`; needs one new string). Comeback dials still flip the
  app's flag code back to the remote screen every 6 s (quiet only in `SessionLifecycle`; goes with C20). `place`
  makes every redial the active session. `retryCapFailure` and `giveUpOnReconnecting` clear the one restore key for
  all Macs. `SessionAudio.shared.end()` runs for any session's empty phase. `advanceFolderUpload` records a change
  before an unchecked send. Stale comment at `Remote/SessionSurface+Connection.swift:8`.
* [x] C35 (unseen on a screen; two owner decisions: rail icons went 46 to 38 points to make room for the open mark, and Search sits in the capsule, which costs the tray 46 points of height). Asked 2026-12-27, landscape pass: the left rail shows only apps with a window (portrait shows the Dock's
  four); holding a rail icon opens the iOS context menu instead of the windows card pointing at the icon; the held
  icon is under the dim; no Search button in the landscape capsule.
* [x] C36. (Apps tray fixed in efdcb989: the lift target is the sheet's resting top, not a travelling sample. Files not reproduced on the pretend Mac; three suspects to check on the phone are in the verify list.) Asked 2026-12-27: the picture moves up and down when Files or the Apps tray opens. Diagnose first.
* [ ] C37. Left by C35: rename `dockWindowsAnchorX` to `dockWindowsAnchor` (it holds either axis now); Spotlight
  sideways leaves room for about two rows and may pick a row on a scroll (`SpotlightPanel.swift:110`); the same
  suspected accidental pick in `CentredWindowPicker`; a pinned app that is installed but neither in the Mac's Dock
  nor running is silently dropped from the dock; "No windows open" is now an unused string; `wiki/DESIGN.md` says
  `dockWidthFraction` 0.9 where the code says 0.96 and has no line for the rail icon.

## Wave 2: client structure (waits on D1)

* [~] C20. (C20.0 to C20.2 dispatched 2026-12-27 evening.) Session lifecycle as one explicit state enum in PeeringKit. The pure part is done:
  `PeeringKit/Session/SessionLifecycle*.swift` (61 tests, including a walk of over 100,000 states compared against
  the old flag logic). Wiring into the app is the adoption steps below and waits on the other session.
  * [x] C20.0. (bca63fdf) One set of ladder numbers: `SessionModel+Reconnecting.swift:22 to 38` and
    `SessionModel+Events.swift:19` read `SessionResume.Ladder.standard`. About 10 lines, no behaviour change.
  * [x] C20.1. (bca63fdf) The dial carries its intent (`connect(..., intent:)`); `isResuming`, `takesOverNextDial` and
    `settleFailedResume` go. About 12 files, 100 lines. Visible change: a terminal failure on a redial stops at
    once. Needs a session-level test against the scripted Mac.
  * [x] C20.2. (bca63fdf; nothing run on a device; twelve behaviour changes listed in the agent report, 20 phone checks) `MacSession` stores a `SessionLifecycle`; the nine flags become computed; writers become events;
    new `MacSession+LifecycleEffects.swift` performs the effects. About 16 files, 350 lines. The largest step.
  * [ ] C20.3. The session persists across dials and the twelve-field carry goes (this is C21). The cost is
    classifying about 140 stored properties as per dial or per session.
  * [ ] C20.4. Remove `SessionResume.isUnderWay` and derive `isReturningFromBackground` from the dial's intent.
  * Live bugs the reconstruction found in today's flag code (read from the code, not reproduced): one Mac's failure
    read as another Mac's resume, leaving a dead session that says ready (`MacSession+PhaseEvents.swift:15`);
    terminal failures on a redial are retried through the whole ladder; `isResuming` left set by every early return
    in `connect`; a closed tab's Mac is redialled (`MacSession+Resume.swift:41` never checks
    `userEndedDeliberately`); `endSession(deliberate: false)` wipes a deliberate end; a quota refusal on one Mac
    stops another Mac's ladder (`MacSession+HostEvents.swift:104`); the attempt counter is reset on the active Mac,
    not the one that became ready (`MacSession+PhaseEvents.swift:137`); the comeback window restarts on every
    failed comeback dial; a double tap tears down the first dial.
* [ ] C21. `MacSession` persists across dials and owns a replaceable wire, which removes the twelve-field carry in
  `Peering/Session/SessionModel+Dial.swift:90`.
* [x] C22. (bca63fdf) `isResuming` and `takesOverNextDial` become arguments of `connect` (a dial intent), not model-wide flags.
  Fixes one Mac's failure being read as another Mac's resume (`Peering/Session/MacSession+PhaseEvents.swift:11`).
* [ ] C23. One ordered event stream per wire, consumed by one main-actor task, instead of a `Task` per event
  (`Peering/Session/SessionModel+Dial.swift:209`). Audio frames leave the main actor, as video already does.
* [ ] C24. Feature stores owned by `MacSession`: `AgentChats`, `Terminals`, `FileBrowser`, each `@Observable` with
  private storage and one `apply(event)`. One struct per chat and per browser replaces the parallel dictionaries.
* [ ] C25. Delete `SessionModel+ActiveSession.swift` and the other forwarders; screens receive the `MacSession` or its
  feature store. An id for a background Mac then routes to its owner.
* [ ] C26. `SessionSurface`: a chrome state machine for panel, keyboard and trackpad (as `PictureViewportMachine`
  already does for the picture), and real subview structs so a latency tick does not re-evaluate the whole surface.
* [ ] C27. Terminals and agent chats as `@Observable` classes, as `SSHTerminal` already is.
* [~] C28 (PeeringKit half done: `Storage/DefaultsSlot` keeps unreadable bytes under `<key>.unreadable`; seven stores moved; app stores dispatched; host stores (push tokens, session list, privacy brightness) and the move of clipboard history and session logs to protected files still open). A typed, versioned, file-backed store whose load returns a result and never saves over an unreadable file.
  Clipboard history and session logs move out of `UserDefaults` into protected files.
* [ ] C29. One app router: notifications, Spotlight, banners and intents submit typed commands to `URLCommandRouter`
  instead of singleton mailboxes (`InAppBanner.shared.openRequest`, `IntentHost`, `NotificationRoute.pending`).
* [ ] C30. A `MacWire` protocol that `ClientSession` conforms to; the seeded fake Mac becomes a conformer and the
  `#if DEBUG` branches leave production methods.
* [ ] C31. A `RemoteFileSystem` protocol with wire and SFTP conformers and one `FileBrowserModel`, replacing the two
  14-method copies. A `RemotePath` value type replaces the five hand-written joins.
* [ ] C32. The app lock as a top-level window, consulted by banners and notification routing.
* [x] C33. (809245c6; nothing run against StoreKit: needs a sandbox purchase, a restore and a refund to confirm.) One `Entitlement` enum from which `relayPlan`, `isPro`, `requiresPurchase` and the rest are derived.
* [ ] C34. `VideoRenderer`: one guard (queue or lock) for every mutable property, or documented per property.

## Wave 3: host structure

* [x] H20. One owner of the listening lifecycle with states `idle`, `starting`, `listening`, `failed(reason)` and one
  teardown.
* [x] H21. A registry of session-scoped side effects with one `undoAll()`, used by last-client-leaves, Stop and quit.
* [x] H22. (2073f20a: `HostCommandRoute` in PeeringKit, no `default:` over a command left in the host. Not run against a live session.) An exhaustive `CommandRouter` with no `default`, replacing the five switches on `RemoteCommand` and the
  optional-closure web in `HostServerCallbacks`.
* [x] H23 (done: `SleepPreventionController`, `VirtualDisplayManager`, `StreamedWindowFit`, `PrivacyModeController`, `HostSessionHistoryStore`, `StreamSettings`; `HostModel` stored properties 83 to 44. Left: the client roster (`connectedClients`, `pairedClientIDs`, `clientNames`, `pins`), the screen watch, `ApplicationControl`). Extract from `HostModel`: `SleepPreventionController`, `VirtualDisplayManager`, `SessionHistoryStore`,
  `PrivacyMode`, `ApplicationControl`, `StreamSettings`.
* [ ] H24. Split `VideoCoordinator`, `HostSession`, `TerminalSessionManager` and `AgentSessionManager` by owned state
  with private fields; no outside code takes another type's lock.
* [ ] H25. Video lifecycle as an explicit state enum on one serial owner; crypto and call-outs leave the lock.
* [ ] H26. Main thread: `VirtualDisplay` create and remove become async, all AX calls go through one helper with a
  timeout on a background queue, 1 Hz loops become notifications where one exists.
* [ ] H27. One serial input queue that owns the gate and the injector; cache "Touch ID dialog present".
* [ ] H28. Terminals get the agent model: byte offset per session, replay from offset, one ordering point. Split out
  `RemoteFileService` and `UploadCoordinator`.
* [x] H29 (`LoginShell`, `LoginShellCommand`; the helper now checks its timeout while output keeps coming; left: `LidCloseSleepControl.run` needs stderr kept apart). One run-to-completion process helper (`GroupProcess.run`) and one `LoginShell`.
* [ ] H30. `TextFocusWatcher` on `AXObserver` with a slow poll as fallback; clear AX flags set on other apps.
* [x] H31. (done: `HostDefaults`, `HostPreference` in PeeringKit/Host; widget app group keys left as literals) `HostDefaults`: typed accessors over an injectable suite, one Codable wrapper that logs and keeps bad bytes.
* [ ] H32. An optional `commandFailed` event so a phone-initiated command can report failure (additive on the wire).
* [x] H33 (settings file edited byte for byte by `ClaudeHookSettingsEdit`, backup refreshed before each write; the consent text still says two hooks where three are written: needs a string change). Claude hook installer: stop reformatting `settings.json`, fix the consent text, refresh the backup.
* [ ] H34. A `FrameTransport` protocol with QUIC and legacy conformers in place of two optionals in `PeerConnection`.
* [x] H35 (pure rules moved to `PeeringKit/Host` with 68 tests; `Tools/HostTests` compiles host sources by symlink and is in `check.sh`). A host test target for teardown, lifecycle and routing (D5, approved). First item of this wave, so the
  rest can be written test first.

## Wave 4: RemoteCore structure

* [x] R20 (`PairingExchange`, `Liveness`, `PictureState`, `PathState`, `RelayMove`, `ReachedMac`, `DialFacts`, `FailureRecord`, `Options`, `ClipboardExchange`; stored properties 70 to 22) Per-attempt state as structs replaced wholesale on teardown: `PairingExchange`, `Liveness`, `PathState`,
  `PictureState`.
* [x] R21 (`ClientLifecycle.take(_:)`; 28 hand-written state writes and phase emits became 2) One `transition(from:to:)` under the lock and one lifecycle source, replacing `HandshakeState`, `Phase` and
  `ConnectStage` as three parallel enums.
* [ ] R22. One `FailureCause` as the only output; relay codes as typed enums with an unknown case; sentences produced
  in the app.
* [x] R23. (committed; RemoteCore 1760 tests pass, both apps build. Shipped builds stay intolerant and nothing tells a sender its peer is tolerant: see R23b.) Unknown-tolerant decoding: skip unknown frame kinds, decode enums to an unknown case. Must stay compatible
  with the shipped build.
* [ ] R24. Events enqueued in order inside the session (pairs with C23).
* [ ] R25. A `ControlLiveness` struct owning its timestamps with `mutating func check(now:) -> [Action]`.
* [ ] R26. One pin store over one backing protocol, with "unreadable is not empty" everywhere.
* [ ] R27. One UDP socket driver for `QuicEndpoint`, `QuicListener` and `VideoDatagramSocket`; tests stand up
  `QuicListener`.
* [ ] R28. Hoist `Target`, `DirectPath`, `Phase` and `Failure` out of `ClientSession`.
* [ ] R29. `ContinuousClock.Instant` everywhere; replace the 25 ms poll in `ClientSession+QuietForget.swift`.
* [x] R30 (a second `connect` is refused with the busy failure in every state) Make the session single-use and delete the half-supported reuse path.
* [ ] R31. Split the module: wire, transport, session; host-only policy moves to a host package.
* [ ] R32. Decode and deliver one frame at a time in `QuicSession` and `QuicFrameLink`, so a size cap can be lifted
  between two frames of one read; then cap frames before the Mac is proven (R6).
* [x] R33. (bf182145; 1721 tests pass; nothing run on a real network.) Asked 2026-12-27 with a phone log (18:11 to 18:20 UTC): the path flaps. (1) The fixed 1.5 s silence rule
  (`CarryOverPolicy.silenceBeforeCarrying`) fires on a tailnet path over cellular right after connect. (2) No
  hold-down: 0.4 s after landing on the relay the mover returns to a direct path by kind, not by measured quality
  (420 ms forward chosen over a 110 ms relay). (3) "the move onto the relay has had no answer" fails a session that
  already moved again (`ClientSession+Liveness.swift:244`). (4) Every log line doubles after a redial ("2 alive").
  (5) Relay key keychain read fails with -25308 in bursts while locked. Do not undo b69346ab (LAN bitrate floor).

## Wave 5: cleanup and conventions

* [x] X1 (1290 lines gone; the client is QUIC only; the relay-over-TCP carrier stays as a live fallback; the host's legacy side is untouched). Delete the client-side legacy transports in RemoteCore (D4, approved); the host side stays for shipped
  peers and the legacy client the tests use moves to test support. Runs after RemoteCore batch B.
* [ ] X2. Inline one-expression policy types (`AgentsEmptyState`, `HostPointerAdoption`, `ControlPayloadSize`,
  `KeyframeInterval` and the rest) at their call sites; merge the three backoffs and the duplicate
  `KeyframeAskPolicy` and `BackgroundRedial`.
* [ ] X3. Split PeeringKit into phone, host and shared; give the package its own string catalog (7 keys are missing
  from the app's).
* [ ] X4. Machine codes beside wire text (optional fields) so the phone stops matching 141 English sentences in
  `Peering/Session/HostWireText*.swift`.
* [ ] X5. Functions over 40 lines, starting with `apply(terminal:)` (238) and `apply(agent:)` (161).
* [ ] X6. Comments: trim history and essays to the one or two lines the project rules allow; fix the stale ones.
* [ ] X7. Singletons to injected collaborators where a test needs them.
* [?] X8. Vendor: record upstream version and local edits, strip example views. Waits on D7.
* [x] X9. Tests no longer leave empty plists in `~/Library/Preferences`: one `TemporaryDefaults` helper per test
  target (PeeringKit, RemoteCore, SSHCore), every `UserDefaults(suiteName:)` site moved onto it. About 16,600 old
  leftovers remain for the owner to remove (dry-run command in the agent's report, relayed in chat).
* [x] X10. (db8b1c37. The share sheet now waits for Done when items were left out.) String batch (catalogs are free since the other session committed): the hook consent alert and row
  caption in `Terminal/Hooks/TerminalHooksRow.swift` name two hooks where three are written and do not mention the
  finished notification; the share extension needs a "some items could not be shared" line; C18's reconnect copy.
* [x] X11. A newer phone file search supersedes the older (`LatestRequest`); the phone still accepts any
  `fileMatches` answer without comparing its query (`Peering/Terminal/MacSession+TerminalEvents.swift:125`), open.

## Needs a device or a scripted peer

* [ ] Host restart after a listener failure (occupy the port, then Start).
* [ ] Stop, Start, then a due routine: it starts once.
* [ ] Privacy Mode on, quit the host: brightness returns.
* [ ] Two Macs open, one dropping while a fresh dial to the other fails: the first still resumes.
* [ ] A scripted peer claiming a paired host id with the wrong key: the stored name and MAC list do not change.

## When everything is done

* [ ] Asked 2026-12-27: install all. The iPhone app on the phone and the Mac host on this Mac, by the repo's own
  install scripts, after `Tools/check.sh` passes. Tell the other session first: it is using the phone and the
  simulators.

## Reported on the installed build, 2026-12-27 evening

* [x] B1. (a384dc26, installed, not yet confirmed on the phone. Cause from the phone log: Disconnect pressed under the Reconnecting cover detaches the renderer, the screen stays mounted, the next session never re-attaches. Fix dispatched.) Picture freezes and source taps stop reaching the Mac after "Back to desktop" from the long-press card
  (host log: display 1 streamed at 13 to 29 fps from 19:53:25 to 19:55:34, no source request arrived). Also a re-ask
  loop at 19:42:45 against the previous host build (the same application asked for 12 times in 15 s).
* [x] B2. (b42606ae: the SwiftUI hold-then-drag on each icon took the scroll; now a UIKit long press. The portrait dock had the same fault.) The landscape rail does not scroll.
* [x] B3. (402632ec) `AgentRequest` handlers end in `default:` (`AgentSessionManager+Away.handleAway`,
  `AgentRoutineScheduler+Requests.handle`): same silent drop H22 removed for `RemoteCommand`.
* [x] B4. (90694082) `InputInjector.perform` still takes `RemoteCommand`; its `.lockScreen` arm is dead. Narrow it to
  `InputCommand`.
* [x] C28 app half (977e2aec): dock layout, agent history, review marks and filter, review tally, remembered
  addresses, queued Mac settings on `DefaultsSlot` (text form and `remove()` added to the slot).
* [ ] C28b. Stores left in `apple/Peering/Session` (after the lifecycle agent is out): `Peering.customMacros`,
  `hostMACAddresses`, `hostLastConnectedAt`, relay report, `PushForgetDebt`. A few lines each.
* [ ] C28c. Property list stores worth a `.propertyList` form on the slot: custom host names, `AgentChatNames`,
  `agentTabOrder`.
* [x] D12. Decided 2026-12-30: what a Mac app marks as secret crosses with a mark, can be copied, and is never shown or
  kept. The history lives in a protected file left out of backups, and an older build's history moves there. Android
  ignores the mark, and the Windows host does not send one.
* [?] D13. SSH stores (`Peering.sshHosts` and friends) need the slot, which means SSHCore depending on PeeringKit or
  moving `Storage/` into RemoteCore.
* [x] B5. (ab557b7b; `HostSessionHistoryStore` left as it is) Host stores with the overwrite pattern: `DisplayPrivacyController` saved brightness, `PushTokenStore`.
* [ ] C20.5. No session-level seam exists for `MacSession`: `ScriptedMac` lives in RemoteCore's test target. Move the
  scripted Mac into a shared test-support target so the lifecycle effects can be driven against it.
* [ ] C19c. A loud redial of a background Mac still takes the screen (needs video gating per session; one shared
  `VideoRenderer`).
* [x] R34. (63c4659f, e9f57e10, 5f9d9c51; the store-side cause of doubled lines is with the logging agent) Follow-ups from R33: the exported log repeats entries (`DiagnosticLogArchiver.drainOnQueue`, drop an entry
  equal to the previous in date, category and message); the relay key is read from the keychain on every access
  (`StoreManager.apiKey`, cache after the first good read, log one failed read per locked episode); `AGENTS.md`
  lines about the 2 s and 1.5 s rules and `docs/quic-transport.md` are stale; the 18:19:05 control stall on a
  trickling forward path needs the Mac's log (consider answering pings ahead of queued keyframes after a path change).
* [x] B6. (4ca2af2d, in host build installed 21:40) Host: a launched app with no window makes the launch poll run a full source switch every 150 ms, each
  failure tearing down the running capture (the 19:42:45 stutter). Dispatched.
* [x] B7. (02d2cd76, built alone in a clean checkout; host video and capture noise still to cut, see B7b) Logging overhaul asked 2026-12-27: doubled lines at the root, noise removal, missing lines. Dispatched.
* [x] B8. Site cleanup (774ba514), committed, NOT deployed: needs the owner's go, relay binary and site together.
* [x] B9. iPhone display name is "Peering" (774ca9b7).
* [x] B10. (tests delivered, commit pending a real-tree build) Port the rail scroll regression test (seed patch and scratch test under the scratchpad `rail` folder) and fix
  the two `LandscapeRailTests` that fail at efdcb989.
* [x] Installed 2026-12-27 21:25 (phone) and 21:40 (Mac host, notarised), both from a384dc26 built in a clean checkout.
* [x] B11. (Phone half 65062344, host half 611d460f, both installed 2026-12-27 23:56 and 23:59. Seen again 22:16 to 22:24 away from home, logs in the scratchpad `away` folder. Two agents: phone waits for the first picture, host starts once and keeps a start across redials.) When the Mac is slow to start its capture (84 s seen under heavy load), the phone fails each dial after
  10 s with "The video channel did not come back." and redials in a loop. The Mac should say it is still starting
  (an optional event) and the phone should wait on that dial instead of dropping it. Wire change: additive only.
* [ ] B12. The host restarted at 21:30:08 on 2026-12-27 with no crash report and no quit of mine: cause unknown.
* [x] Owner confirmed on the phone 2026-12-27 after the 21:40 installs: connects quickly, dock and rail scroll, the long press card works.
* [x] R23b. (done: `skipsUnknownMessages` in both hellos, `peerSkipsUnknownMessages` on both sessions) Mark tolerant peers: an optional hello field (additive) saying "skips unknown messages", so a sender can
  drop the capability guard for a new command when the peer has it. Until then every new command keeps its guard.
* [x] R23c. (done; host session code covered by build only) Host leftovers of R23: `PeerConnection.appendAndDrain` (TCP path) and chunk-reassembled commands still
  use the strict decoder; `ClipboardPayload.Kind` is not tolerant; requests are decoded twice on the Mac (filter,
  then session): adopt `decodeIfKnown` in `HostSession+Commands` and drop the filter pass.
* [ ] R23d. Android and Windows do not match yet: both close on an unknown frame kind; Windows closes on an unknown
  `RemoteCommand` case. Needed before any new frame kind is sent to them.
* [x] B13. (65062344) Reconnecting cover lifts on a timer before this dial has a picture (frame count is per app life), showing
  the old frame and the "no picture" card with Retry. With B11, phone agent.
* [x] B14. (65062344) Keyboard and key bar come up over the Reconnecting screen and cover Disconnect; the Mac illustration
  collapses to a tiny icon over the first row. With B11, phone agent.
* [x] B15. (18979426, cause not reproduced: fix removes the only fade that can hide a paired row; not installed yet) Home shows "1 Mac found" and no Mac card (owner's screenshot 22:26, after Disconnect). Dispatched.
* [~] B16. (paused: large phone done, small phone and the list at the end of this file not done) UI and UX audit of the phone app asked by the owner 2026-12-27. Dispatched; fix agents follow for real issues.
* [x] Build rule since 2026-12-27 22:40: every agent runs heavy commands through the scratchpad `locks/heavy.sh`
  (one at a time). Load had reached 580 and made the host's capture take up to 85 s to start.
* [x] C33b. (adc4777a and the test commit; four unused string keys remain) Left by C33: `PaywallShotTests` needs `-Peering.grandfathered 1` in its launch arguments or it opens the
  unlock paywall; stale `StoreManager.activeTier` comment in `SSHLockFlowTests.swift:14`; `wiki/DESIGN.md:606` and
  `wiki/PLANS-AND-FEATURES.md` still name `PlanAccess.swift`; two strings now unused in the catalog; the quota note
  says "Your subscription is active" while the store answer is unknown (needs a string); the install lookup has no
  time bound; dead members in `StoreManager.Tier` (`best(of:)`, `sold`, `isRecommended`, `features`).
* [x] D14. (Owner confirmed both, 2026-12-27.) Owner to confirm two purchase choices made by C33: the tour no longer ends on the paywall while the store
  has not answered (reverses b62c95f4), and an install whose App Store lookup fails still must buy (no way past the
  paywall by being offline).
* [x] B11h. Host half of B11 (611d460f): the picture start waited on a system lookup made only because sound was asked
  for with the host's own sound excluded (14 s and 94 s on 2026-12-27). Picture starts without sound, own sound no
  longer excluded, one start per attach, silent capture restarted. Not installed yet.
* [x] B7b. (host build ok, not seen in a real log) Host log noise the logging agent could not touch: `bitrate updated` to debug, tally `encoder dropped a
  frame`, catalogue line only on change, `send path` only when something dropped or once a minute, `encoding is slow`
  every 60 s, the doubled capture start and stop lines, and a window title logged publicly in
  `CapturePipeline+Lifecycle.swift` (use `source.stableID`). Also `OffDesktopInputGate` hold and release lines.
* [x] B7c. (15c98e25: no double call existed, dead switch removed) The session note "Disconnected" is written twice per ending (`show(.disconnected)` from the phase and from
  `closeDial`); every archiver read walks the whole process log; `DiagnosticLogArchiver.clear()` can race a drain.
* [x] C17b. (e605f82a; not seen on a simulator) Left by C17: the hub bar title reads the shared browser path (`TerminalHubScreen+Agents.swift:167`);
  rename the `FolderTopBar` enum (it only holds two title helpers); two back chevrons stacked on the hub's Files tab
  below home; the picker titles home by account name while Files says "Home"; a browser's own folder does not follow
  a rename or delete done elsewhere; `upRow` and the list body exist twice; tapping the top agent card in the + panel
  did nothing under XCUITest (not diagnosed).
* [ ] B11f. Tell the phone the Mac is still starting its capture: a host notice with a new code, sent when a start
  runs past 2 s and cleared at the first frame; a newer phone lengthens its wait while it stands.
* [x] Installed 2026-12-27 23:56 (phone) and 23:59 (Mac host, notarised), both from 65062344 in the clean checkout.
* [x] B11p. (15c98e25 failure stands; Retry button with the audit fixes) Left by the phone half of B11: after the 45 s "not sending its screen" failure the ladder still redials
  (`SessionResume` treats `.videoLost` as retryable); two new English strings untranslated ("The Mac is still
  preparing its screen.", "The Mac is connected but is not sending its screen. Try again in a moment, or restart
  Peering on the Mac."); "No picture yet" and "Your Mac has not sent one yet" are now unused in the catalog;
  switching between two open Macs still shows the last frame until the resumed picture arrives; at the largest text
  size the active step can sit below the fold; RemoteCore whole suite not rerun after the last test edit.
* [x] B15b. (9d9e3a14 list, 0be8632d overlay) Left by B15: `ServiceDiscovery.teardown` empties `current` without emitting, so a restart that finds
  nothing leaves "1 Mac found" stale (`ServiceDiscovery.swift:191,227`); the connecting overlay can be stranded when
  its fade task is cancelled in the last sleep (`ContentView+Connecting.swift` about 212); a nearby unpaired row still
  uses the arrival fade; two picture view rebuilds 30 ms apart after Disconnect are unexplained.
* [x] B10b. (tap mapping: app right, tests fixed, 5 of 5 twice, red on a broken mapping; the other leftovers in this line stay open) Left by B10: four of five `TouchMappingTests` fail in portrait (y 0.87 where 0.5 expected), maybe a real
  mapping fault with the trackpad panel open; the onboarding ghost `StickMouse` is listed by XCUITest although hidden
  (check VoiceOver); `SeededAgentChat.openHub` waits 15 s for a tile that never stays; `SentCommands.dockButton`
  costs 4 s a call; the picker's preview offers "Edit this file"; stale comment on `picksToSave`; the
  `DockAppHold.swift:36` scroll view guard has no test depending on it; frozen picture UI test needs two DEBUG hooks.
* [x] B7d. (done, no automated test) A window title still reaches the public log indirectly: `CaptureEngine.swift:84` puts `descriptor.title`
  in `CaptureError.sourceUnavailable`, which is logged with `String(describing:)`. Build the logged text without it.

## Paused 2026-12-28 about 00:40: where to resume

All agents were asked to stop. HEAD is 8723f070 on `main`. Installed on the phone and the Mac: 65062344 (so the
home card fix 18979426, the UI tests 004be71d and the host log cleanup 8723f070 are committed but not installed).
Helper scripts are kept in `docs/plans/resume-tools/` (`heavy.sh` build lock, `hunks.py` hunk staging, `rules.md`
agent brief) because the session scratch folder may be gone; the clean checkout used for installs was a detached
worktree there and has to be made again (`git worktree add --detach <dir> HEAD`, copy `apple/RemoteCore/Binaries`
in, link `apple/.env`).

### Uncommitted in the working tree, by owner

**Connection leftovers (B11p, B7c, B15b): written, never compiled, never tested.**
Files: PeeringKit `SessionResume.swift`, `Session/SessionLifecycle+Events.swift`, `Session/SessionLifecycle+Dialling.swift`,
new `ConnectingOverlay.swift`, tests `SessionResumeTerminalTests`, new `SessionLifecycleNoPictureTests`,
`SessionLifecycleGoodbyeTests`, `ConnectingOverlayTests`; RemoteCore new `HostListReport.swift`, `ServiceDiscovery.swift`,
new `HostListReportTests`; phone `Session/MacSession+PhaseEvents.swift`, `Session/MacSession+EventLog.swift`,
`App/ContentView+Connecting.swift`.
- B11p: `.pictureNeverStarted` is final (`SessionResume.isTerminal(reason:cause:)`), no redial. No Retry button yet:
  needs one calling `model.reconnectToLastHost()` in `App/ConnectingView.swift` and
  `Connection/HostPickerView+Failure.swift`.
- B7c: no double call exists in the tree (bca63fdf fixed it); only a stale comment and a dead parameter removed.
- B15b list: `HostListReport`, 3 s grace after a browser teardown, then listeners get what the new browser found.
- B15b overlay: every exit of the fade task goes through `ConnectingOverlay.after(_:)`.
Next: PeeringKit and RemoteCore whole suites, iPhone build, rules check; read `App/MacGrowFromCard.swift` for
`isReturning` going back to false part way; then commit.

**Host preferences and leftovers (H31, B7d, H20d, H20f): nothing written, design only.**
- H31: reuse `DefaultsSlot` (`PeeringKit/Storage/DefaultsSlot.swift`) for JSON keys (already used). Native plist keys
  need `HostPreferenceValue`, `HostPreference<Value>`, `HostDefaults` in `PeeringKit/Host` (keys byte for byte, wrong
  typed value kept and reported once, tests on `TemporaryDefaults`). Call sites: `HostModel.swift`, `+Lifecycle`,
  `+Events`, `+Capture`, `SleepPrevention/*`, `Terminal/TerminalSessionManager+UploadHousekeeping.swift`,
  `Display/LargerTextWhileStreaming.swift`, `LargerTextRow.swift`, `Update/UpdateNotifier.swift`,
  `Agent/Sessions/AgentAlertPreferences.swift`, `Sessions/HostSessionHistoryStore.swift`, `Analytics.swift`,
  `Terminal/PushTokenStore.swift`, `Privacy/DisplayPrivacyController.swift`, three `@AppStorage` sites. Leave out the
  widget's app group suite and `Spaces/SpaceSwitching.swift`. `SleepPreventionController.swift` is at 294 lines.
- B7d: give `CaptureError` a `logText` and make its `description` return it (covers every `String(describing:)` site,
  three of them in `Video/`); check the `localizedDescription` sites (`StreamPacer.swift:98`,
  `ScreenCaptureSourceResolver+Previews.swift`, `SpacePreviewCache.swift:101`, `VideoCoordinator+Catalogue.swift:61`).
- `mdfind` cancel looks already done (`TerminalSessionManager+Search.swift`, `LatestRequest`): confirm and close.
  `AGENTS.md` notes on HostTests, `HostListening`, `SessionEffects` not written. The two quit races not analysed.

**Portrait tap mapping (B10b): the app is right, the tests were stale. Rewritten tests compile, never run.**
Measured on a simulator: the app sends the spot drawn under the finger in all three states (fitted, zoom 2.5,
zoom 4 with pan). Since 2026-12-21 a portrait session opens with the trackpad sheet up and the picture lifted above
it; the tests (2026-12-13) assumed a centred picture, so the window's middle is 87% down the lifted picture.
Files: `PeeringUITests/TouchMappingTests.swift` (rewritten: reads the picture's frame from a screenshot before each
tap), new `PeeringUITests/GridPicture.swift` (seeded grid writer and screenshot reader).
Next: apply `docs/plans/resume-tools/touchmap-pending-patch.py` from `apple/` (precision of the frame reading), run
the five tests on an iPhone 17 Pro simulator (signed build), check the pinch test still zooms, then show red by
making `normalized(_:)` in `Remote/SessionSurface+Gestures.swift` use `picture.user.pan` in a scratch copy only.

**Files and paywall leftovers (C17b, C33b): all ten items edited, iPhone build ok, PeeringKit tests not green yet.**
Files: `Files/FolderTopBar.swift` deleted, new `Files/FolderTitle.swift`, `FolderUpRow.swift`, `FolderRows.swift`;
`Files/FolderBackButton.swift`, `MacFilesScreen.swift`, `FileBrowserPanel.swift`, `FileBrowserPanel+List.swift`;
`Agent/Hub/AgentFolderPicker.swift`, `+List.swift`; `Terminal/TerminalHubScreen.swift`, `+Agents.swift`; PeeringKit
`BrowsedFolder.swift` (`follow(_:)`) and five new tests; `Store/StoreManager+Tier.swift`;
`PeeringUITests/PaywallShotTests.swift`, `SSHLockFlowTests.swift`; `wiki/` docs (gitignored).
- Missing: a green PeeringKit run (the last one failed to compile the agent's own tests, since fixed, not rerun);
  a look on a simulator at the hub bar title, the single back chevron and the picker's "Home".
- Choices: the hub's Files tab uses `folderBackButton` (one chevron below home, the hub's back at home); editing in
  the picker's preview is kept and the comment changed to match; launch argument is `-Peering.grandfathered 1`.
- Left: dead `Up` struct and `up` parameter in `Terminal/HubLargeTitle.swift`; four unused string keys ("The relay
  stopped the session", "Your plan has no daily limit, ...", "Unlimited time away from your own network, relayed or
  direct", "The sharpest picture over the relay"); the rename and delete follow rule has no session-level test and
  the picker is not wired to it.

**UI and UX audit (B16): large phone covered, paused. Findings, none fixed yet unless noted.**
Lines are from 809245c6. Real issues, to schedule:
- U1. Largest text size breaks screens: status pill clipped, Settings "60 fps"/"HEVC" one letter per line, paywall
  loses its plans and does not scroll, Add a Mac link over the step text, home card instruction truncated, chat body
  and composer do not grow while tool card titles do. 388 fixed font sizes, no `dynamicTypeSize` limit anywhere.
  Decide per surface: cap chrome, let reading content scale, make the paywall scroll.
- U2. Settings "Dock" row dead in its middle: `Settings/SettingsTab+Interaction.swift:32` lacks
  `.contentShape(Rectangle())` (the Upgrade row has it).
- U3. Tapping an unreachable Mac: a spinner on every paired card forever, no words, no cancel
  (`HostPickerView+HomeRows.swift:30` uses the global `isWaitingForHost`; `pendingHostID` only clears on Bonjour).
- U4. Two paywalls contradict: a dial raises "Try Peering free for 14 days", Settings Upgrade says "Free includes 30
  minutes a day" (`SessionModel+Dial.swift:25`, `SettingsTab+Access.swift:29`, `PaywallView+Reason.swift`).
- U5. "Resuming the picture" on a first connection (`Remote/ConnectingSequence.swift:35`): say "Starting".
- U6. The notification permission alert lands over the connecting screen on the first dial
  (`SessionModel+Dial.swift:65`): ask when first needed, after a line of explanation.
- U7. A failed dial offers only Dismiss, sentence English only and not localised
  (`RemoteCore/ClientSession+Connect.swift:109`, `App/ConnectingView.swift:30`). Pairs with the Retry in B11p.
- U8. Changes says "No changes" while still asking the Mac (`AgentChangesScreen+Rows.swift:9`).
- U9. A "Mac sent a file" card covers the whole top bar, Disconnect included (`Files/ReceivedFileCard.swift:113`).
- U10. In landscape the approval card covers the whole chat (`Agent/Approval/AgentApprovalSheet.swift`).
- U11. Menu item reads "No MAC address on file yet." in place of "Wake Mac on LAN" (`HostPickerView+HomeRows.swift:142`).
- U12. Failure and status copy with internal words: `FailureText.swift:10,22,28,30,32,38,46`,
  `HostPickerView+Failure.swift:68` ("connect from Nearby", raw "Detail:"), `MacSession+VideoEvents.swift`
  ("video channel", "control channel", "keyframe"), Settings "Ask how to use a Mac on connect", "This phone can be
  reached: No", the Notifications footer.
- U13. No confirmation: Clear logs (`Settings/ExportLogsRow.swift:54`), Reset dock (`DockEditorScreen.swift:20`),
  terminal history Clear (`TerminalHubScreen+History.swift:107`).
- U14. "Protect paired Macs" switch has no VoiceOver name (`HostPickerView+HomeCards.swift:155`).
- U15. Touch targets under 44 pt: paywall footer links 13 pt tall, "Search again" 28x28, Trusted Macs "Forget".
- U16. Chat miniature exposes tiny inner rows as buttons; the picture has no accessibility description.
- U17. A tracked DEBUG seed carries a personal Mac name: `Agent/Hub/AgentsPanel.swift:14`.
Already fixed tonight: the cover lifting on a timer, keyboard over Reconnecting, the collapsed Mac drawing, the empty
home card, and "The video channel did not come back" for a slow Mac (65062344, 18979426).
Arguable, for the owner: status card closes after 2.5 s with Disconnect inside; tertiary text contrast 2.4:1 (set by
DESIGN.md); white primary buttons (Save, Allow, tour) beside blue ones; outlined cards left in agent screens (tool
cards, usage sheet, Deny); sparkles icon on Upgrade; three ways to disconnect that behave differently; chat jumps
after returning from background (seen once); file preview text under the bottom controls.
Not audited: iPhone SE entirely, the status card open, reconnect and relay failure states, dock with apps, Mosaic,
routines, launcher, review, commit sheet, terminals, send to Mac, SSH, settings pickers, mode chooser, purchase
flow, widgets, Live Activity, PiP, VoiceOver, middle text sizes.

## Resumed 2026-12-28 09:54

Built and tested the paused tree: PeeringKit 2609 pass, RemoteCore 1791 pass (after moving mutating calls out of
test macros in `HostListReportTests`), iPhone build ok, app and UI tests compile for the simulator. Committed:
e605f82a, adc4777a, 15c98e25, 9d9e3a14, 0be8632d and the paywall test. Running: touch mapping tests (resumed), host
preferences (resumed), three audit fix agents (connect and home: U3, U5, U6, U7, U11, U12, U14, U15; settings and
paywall: U2, U4, U13, U15, U17, U1; session and agents: U8, U9, U10, U16, U1, outlined cards).
Host agent done 2026-12-28: H31, B7d, the quit race on the sleep setting (`CommandDrain`, `SleepCommandGate`), held
input released at every quit, AGENTS.md notes; `mdfind` cancel was already in the tree. Left: "held input and
privacy still wait behind the QUIC close" (H20f), `hostWidget.*` keys as literals in two targets, the quit race
through the administrator dialog. Not run on a real host.
* [ ] R23e. Left by R23b and R23c: `docs/protocol.md` lines 20, 61 and 216 are stale (unknown kinds and cases are
  skipped now; add `skipsUnknownMessages`); AGENTS.md wire section has no note on tolerance or the flag.
  R23d detail (Windows `framing.rs:234`, `connection.rs:207`, `peering-quic/session.rs:139`, `dispatch.rs:111`;
  Android `Framing.kt:140`, `ReaderLoop.kt:32`, `LanVideoLane.kt:96`): add a tolerant `next_known_frame` / `nextKnown`
  and a one-key case-name check before closing on an undecodable command. Neither port may send the flag before.
* [~] X5. First half done (terminal handler 233 to 33 lines, `TerminalRoster` with 29 tests). Left: `apply(agent:)`
  (161 lines), the terminal file cases (need `RemoteDirectoryKey` and friends moved out of
  `Peering/Terminal/RemoteDirectory.swift`). Oddities pinned by tests, not fixed: attention for an unknown shell still
  selects it; a shell that exits while marked waiting keeps the mark for good; a new shell closed before the panel
  took it leaves `newTerminalID` set; `.created` for an id already held resets its output and grid.

## State 2026-12-28, after commit e6374e77 at 11:41

Committed since the resume: 004be71d to 20788f0a (see `git log`), then 401a21f8 (idle redraw: `PadSwell`, the
wordmark sweep stops under a session) and the session and agents audit fixes 980ca381, 1ab8b0cf, ea376a62,
1f843b02, 947527cf, 7f94a7bc, e6374e77 (U8, U9, U10, U16, U1, filled cards, notification ask from agents).
Profile (simulator, optimised Debug, pretend Mac): idle session screen 66 to 81 ms of CPU per second before, 2.5
after; launch is loader and SwiftUI type setup, the app's own code is about 12 ms; video path not measurable on the
simulator. Flame graphs and folded stacks are in the session scratch folder `perf/`.
Full `Tools/check.sh` running on the clean checkout at e6374e77. Nothing after 65062344 is installed on a device.
Dispatched 2026-12-28 right after (five agents, separate folders):
* [~] X5 second half: `apply(agent:)` into PeeringKit rules (Peering/Agent/Session, PeeringKit).
* [~] R25 `ControlLiveness`, R29 narrowed to the QuietForget poll (RemoteCore only).
* [~] H20d, H20f: prove or fix the two quit races (PeeringHost, HostTests, PeeringKit/Host).
* [~] Phone follow-ups: hub card as one accessible element, top chrome reported by the immersive disc and the hub,
  `TopChrome` in its own file, toast Cancel leaving the banner on Fetching and the ambiguous Cancel in
  `ReceivedFileTests`, welcome button padding, one large-text stacking in `Controls`, dead `Up`.
* [~] R23e docs, the owner's Mac name out of tracked files, string catalogs brought in line (only this agent edits
  `.xcstrings`).
Left by the session and agents fix agent, not dispatched: about 35 outlined chips and hints in `Agent/`, the
approval sheet mixing fixed and scaling type, pretend Mac never answering Changes, iPad and small phones not looked
at.

## State 2026-12-28, after commit 3baae254 at 12:33

First wave of the day landed and is committed: 37ed76c1 (X5 second half, `AgentRoster`; terminal file cases still
left), 8d9555a5, 7aeda189, 061385fb (H20d, H20f; left: administrator dialog route bypasses the sleep gate, privacy
mode still waits behind the QUIC close), 006a9660 (R23e docs), cab6f5dd (neutral Mac name), d188f70f and 9cf4dee1
(catalogs: 97 keys translated, 574 unused keys removed in its own commit), 6fa4808b (R25 `ControlLiveness`, R29
narrowed), 5ba9af16, 64d7faa8, 901b1bdd, 1d51a45d, 3baae254 (phone follow-ups). `Tools/check.sh` passed in full at
e6374e77; a second run at 6fa4808b is in progress. Phone unreachable from the Mac since the morning, so nothing
after 65062344 is installed on it; the Mac host install follows the second check.
Dispatched right after (five agents, separate folders):
* [~] C28b, C28c, C37: phone stores onto `DefaultsSlot`, the property list form, the anchor rename.
* [~] R32 then R6: one frame at a time in `QuicSession` and `QuicFrameLink`, then the size cap lifted at ready.
* [~] H24: the four host managers split by owned state, with a property and guard table.
* [~] Phone UI: remaining strokes in `Agent/` and the toast, top chrome on pages pushed from the hub, the toast
  under a sheet, two stale UI tests, approval sheet type scaling.
* [~] R23d: Android and Windows tolerance, the flag sent only once a port really skips.
Found, for the owner: `relay/site/media/v1/photos/.claude/skills/` is tracked in the public repo.
Oddities pinned by the `AgentRoster` tests, not fixed: a stream event on a never-read chat sets its listed state to
the tail's; a stale stream event still clears the failure; a `.child` approval is not recorded as resolved; a failure
for an unknown chat is filed as the routines' failure; `.created` for a held chat asks for the whole history again;
`newAgentSessionID` survives a close; queue changes for an unknown chat are stored anyway.
Mac host installed 2026-12-28 12:43 from 3baae254 (build 202612280, notarised, listening, registered with the
relay; previous copy kept in the session scratch folder as `host-previous4`). `Tools/check.sh` passed in full at
6fa4808b. Phone still unreachable from the Mac.

## State 2026-12-28, after commit 846ffd54 at 13:23

Second wave landed and is committed: ff639f7c (R32), e06bcd98 (R6: 64 KiB until ready, lifted in the frame that
makes the session ready), 86defe4b, 2f68ccc5, 4c370f8d (R23d: Windows and Android skip and send the flag; docs),
529adee5 (C37 rename only), 1df18dc0, a386f906 (C28b, C28c), 3ac6468c, 81a6a2e9, d98e0b6b, 0ca171dd, 846ffd54
(H24: eight host value types, four managers split). ff639f7c was built alone with its tests; the other commits of
this wave were built only as a combined tree by their agents.
Left by these: C37's Spotlight row pick and the pinned app rule (design calls); `Peering.hostNames` still a raw
write; `Macro` not in PeeringKit so its store test uses a mirror type; Windows skips a whole message on an unknown
optional enum field unless `known_value` is used.
Running: phone UI (strokes, top chrome on pushed pages, toast under a sheet, two stale UI tests, approval type
scaling); C20.5 then C20.4 (test-support target for the scripted Mac, `isUnderWay` removed); small-phone and
VoiceOver audit (read only, findings S1...); `wiki/DESIGN.md` against `Theme.swift`; host guard fixes from H24's
table (unguarded callbacks, `externalApprovals` set after start, session fields read outside the lock, calls out
under a lock).
Not installed: everything after 3baae254 on the Mac host; everything after 65062344 on the phone.
`wiki/DESIGN.md`, `STATE-MACHINES.md` and `COMPETITORS.md` brought in line with the code 2026-12-28 (`wiki/` is
gitignored, so there is nothing to commit; originals and diffs in the session scratch folder `design-audit/`).
Rule contradictions it found in code, to schedule after the phone UI agent lands:
* [ ] Outlined cards outside `Agent/`: `Peering/Terminal/TerminalFailureCard.swift:53`,
  `Peering/Design/InAppBannerView.swift:53` (border and shadow), host `HostStatusView.swift:207` `priorityPanel()`
  (border and shadow) and `HostStatusView+Sidebar.swift:46` (blue border); `rowSurface()` copied inline at
  `Peering/Terminal/AgentEmptyState.swift:53`.
* [?] For the owner: green and orange status marks against "no accent hue except the one state blue" (Mac cards,
  tab strip, SSH cards, panel tiles; host menu bar uses raw `Color.orange` and `Color.red`); `AgentUsageSheet`
  outlined on purpose; the tour no longer draws the phone frame, so DESIGN.md section 7 and CLAUDE.md's "phone frame
  used in the tour" are stale prose; the plan badge section has no code behind it; `wiki/PROTOCOL-V21.md` says a
  new field needs a protocol bump, against CLAUDE.md and the code.

## State 2026-12-28, after commit 79e6ca27

Committed since 846ffd54: a10b62c3 (two stale UI tests), 2693a811 (approval sheet type and buttons in reach),
34c1b9f1 (offer banner on pushed pages, toast under a sheet), 084b49a2 (agent screens filled), b0bd9ee4 and d81a3427
(H24 guard table fixed: callbacks at construction, session fields under the lock, no calls out under it, the
`externalApprovals` race closed, `ReleasedConversations` pruned, upload sweep start and end decided under the lock),
79e6ca27 (AGENTS.md names the host's flag as the code does).
Full `Tools/check.sh` started on a clean checkout of 79e6ca27 (log in the session scratch folder,
`perf/check-79e6ca27.log`).
Running: C20.5 then C20.4 (waiting on its own test run); small-phone and VoiceOver audit; last outlined cards, "on"
chips, slash hints and toast at the largest text size, "Needs you" label; host leftovers (close racing a prompt,
privacy mode order at quit, the administrator sleep route and the gate, lazy scheduler state, `pushableTokens`
calling out under its lock, `terminate()` on an unlaunched shell, `contents(of:)` length).
Not seen on screen after 084b49a2 (no seed reaches them): review screens, commit and reject sheets, routine rows,
the queued bubble, the terminal page's banner placement.

## State 2026-12-28, after commit d518693b

74ec4220 (C20.5): `RemoteCoreTestSupport`, a test support library with the scripted Mac; PeeringKit tests drive a
real `ClientSession` against it (`ScriptedMacSessionTests`, serialized, keychain gated). A full `MacSession` test is
still blocked: it is app-target code and the app's test target cannot take the dependency without a project edit.
d518693b (C20.4): `SessionResume.isUnderWay` and the stored cover flag are gone; `SessionLifecycle
.isReturningFromBackground` reads the state plus one stored bit, `Run.metAppReturn` (intent alone disagreed with the
old flag in three ordinary cases). Two deliberate differences from the old flag, pinned in
`SessionReturnOldFlagTests`: a drop found in the 900 ms before the return is handled now reads "reopened"; a Retry
after the return was over now reads "dropped". Not seen on a device.
Open from it: the support target imports `Testing` from a non-test target, untested on CI's older compiler.
Dispatched: wire-to-roster mapping into PeeringKit and the X5 terminal file cases, then R24 and C23; R26 pin store.
Still running: small-phone audit, last outlines, host leftovers, full check of 79e6ca27.

## State 2026-12-28, after commit ed586c52

Committed since d518693b:
* Host leftovers: 146ca21c (a closed chat leaves the table before it is stopped), f00aa515 (quit lights the panel
  before waiting on the close), b748f6f0 (sleep claim kept while an administrator dialog is open), 6c14ba3a,
  8fb0ada5, 698ac668 and dd564849 (nothing is started once quit has begun).
* R26: d5a98e29, 018063b9. One `PinStore` over `PinBacking`; unreadable is never empty; the host refuses a hello
  with `pairedDevicesUnreadable`; shipped bytes pinned by `PinStoreShippedFormatTests`.
* Same bug elsewhere: 94998954 (SSH known hosts, credentials, passcodes), 2f405020 (device ID not minted when the
  stored one could not be read).
* Mapping and X5 rest: 81dd6b36 (`TerminalRoster+Wire`, `AgentRoster+Wire`), b59d8e1b (`Files/` rules).
* R24, C23: dd91790e (`ClientSession.events`), c5be291a (`DialBound`), ed586c52 (one reader per wire, sound off the
  main actor). The Mac's order holds only within one QUIC stream, not across shells, chats and files.
* UI: 5d3ec0f4, c42cea75, fff0f518 (last outlines, on chips, hints and toast at large text).
* Owner's bug: 7a640606 (upright, a zoomed picture shorter than the screen never followed the pointer up or down).
Open from these:
* [ ] A pointer under the portrait dock is not followed (the dock's reported frame can be stale when hidden).
* [ ] `RemoteDirectory` and `RemoteFilePreview` still in the app (about 18 files use them).
* [ ] A corrupt SSH keychain entry refuses forever: needs a "forget saved servers" control. Passcode `set` on an
  unreadable store turns that server's lock off.
* [ ] `PhoneFailure.sshCases` lacks `hostKeysUnreadable`; ignored `credentials.save` results in `SSHModel`.
* [ ] `ClientSession.pinCheck` reads the pin store twice; `ContentView.coversPairing` and `HostRecordLimits.pruned`
  treat unreadable as empty (display only); `StoreManager.persistedKey` mints over a non-UTF-8 relay key item.
* [ ] The UTF-8 trim loop exists three times (`RemoteFileKind`, `SSHFileService+Changes`, `FilePreviewRead`).
* [ ] `docs/` still cites `PeerPinning.swift` line ranges for the pin store.
* [?] Blue-toned banners for asks; white-filled primaries ("Review", "Use", "Allow", "Save"); offer card tone 24%
  against 22% elsewhere.
Running: device ID call sites in `Peering/Session`; host card for an unreadable pin store plus catalog strings;
small-phone and VoiceOver audit; full check of ed586c52.
Full `Tools/check.sh` on a clean checkout of ed586c52: every step ok except RemoteCore, 1885 of 1886 passed. Failed
once: `QuicRetransmittedInitialTests` "a handshake completes on the one connection after its Initial was sent twice"
(11 s, `completeHandshake()` false). Rerun alone on the same checkout: 3 of 3 pass. Nothing committed today touches
that path after the check that passed at 79e6ca27. Cause not found.
* [ ] That test is timing sensitive under a loaded machine: find why the handshake did not complete in its window.
ed626b41 (device ID read again at foreground and dial) is after this check.

## Host installed 2026-12-28 15:31 from 26b8fd54

Build 202612280, "notarised and verified", `spctl` Notarized Developer ID. Old host quit, new one listening on TCP
and UDP 51515, registered with the relay, no crash report. Old copy in the session scratch folder,
`host-previous5`. Contains everything up to df7ed2be (host card) and 26b8fd54.
Not in it: anything committed after 26b8fd54. The phone is still on 65062344 (unreachable to devicectl all day).
Committed after the last full check: ed626b41, df7ed2be, 26b8fd54 (the release script built 26b8fd54 itself).
Dispatched 15:20: C34 plus the dock and landscape visible area for pointer following; R28 then R22; H27 then H25.
Still running: small-phone and VoiceOver audit.

## Small-phone and VoiceOver audit, 2026-12-28 (iPhone SE simulator 375x667, large, xxLarge and largest sizes)

Shots, element dumps and the walk driver are in the session scratch folder `audit-se/`. VoiceOver was not run:
findings come from XCUI element dumps. Dispatched 15:40 as two agents (layout; accessibility and text size).
* [~] S1 hub Files tab in landscape draws rows over the title, search and chips (`Files/FileBrowserPanel+List.swift`,
  `Terminal/HubSplitView.swift`).
* [~] S2 mode chooser taller than the screen, not scrollable (`Mode/SessionModePicker.swift`).
* [~] S3 portrait dock runs off the bottom on a phone with no home indicator (`SessionSurface+Chrome.swift:185`).
* [~] S4 pairing footer floats over the steps with no backdrop (`Connection/PairingLayout.swift:54`).
* [~] S5 VoiceOver: the portrait status pill is not a button (`SessionSurface+Status.swift:141`).
* [~] S6 agent launcher overflows upward with six or seven agents (`TerminalHubScreen+Agents.swift:28`).
* [~] S7 largest text on SE: clipboard panel actions, routine editor, dock app card, home lines, tour chip.
* [~] S8 home card "Terminals" reads "Termi..." at every size. S9 hub tile title cuts the folder.
* [~] S10 decorative icons read out with system names. S11 home card buttons come before their Mac, unnamed.
* [~] S12 tap targets under 44 pt (tour Skip and Next, "Get Peering for Mac", Files chips and Sort, weekday chips,
  clipboard actions, question options, composer plus and mic, dock app card rows).
* [~] S13 Add a Mac sheet shows a failure left from another Mac. S14 two identical back chevrons in landscape hub.
* [~] S15 picker values wrap with room to spare. S16 three truncated placeholders and titles.
* [~] S17 Settings footer prints version and build though equal. S18 smaller VoiceOver details.
* [?] Arguable, for the owner: S19 home content under the status bar with no scrim; S20 first views with content
  under bottom chrome; S21 hub tab strip shows two of three tabs; S22 hyphenated Settings titles at the largest
  size, no close button on the paywall sheet, file card over the hub guide.
Not reached by the audit: Changes, review and commit screens, routines list, attachments, reconnecting and relay
failure cards, pairing, purchase, SSH, widgets, Live Activity, PiP.
Trap found: `-Peering.seedFakeMac 1` without `-Peering.seedConnectState` browses Bonjour and finds real Macs.

## State 2026-12-28 17:35, after commit 2b892639

* [x] C34 VideoRenderer: one stated guard per property (0a833d3f). Not seen on a device: background and return on a still screen.
* [x] Pointer under the upright dock is followed, and landscape visible top (C19 first half) (1403809b). Sideways only the rule is tested.
* [x] SSH unreadable host keys filed under the host key stage (fca4bc6c).
* [x] `QuicRetransmittedInitialTests` stall: the test's hand-driven phone never ran its retransmission timer (2b892639).
  Reproduced by losing the first flight on purpose; that a datagram was lost in the failed full check is inferred.
* [ ] C19 second half: Reset zoom overshoots under a sheet.
* [~] R28 and R22, H27 then H25, SE layout, SE accessibility: running on Opus agents since the Fable limit stopped the
  first ones. Handover briefs are in the session scratch folder `handover/`.
* [x] R28 types out of `ClientSession` (b0bbb4f9). Old nested names remain as aliases; about 200 call sites still use them.
* [~] R22 typed relay and host codes, `FailureCause` top level (5231fad5). Left: failures with no cause still show English
  (Mac-reported errors, pairing refused, no random bytes, pairing state lost, `ClientConnection.Failure.transport`,
  `SessionFailure.identity`); needs new phone strings, then `failureCause` can stop being optional.
  `FailureReason` stays separate: deriving it from the cause would change analytics.

## State 2026-12-28 18:05

* [x] SE audit layout: S1, S2, S3, S4, S6, S13, S14, S17 (a75fab6c to ee07ac43). Not seen moving: the launcher's card animation.
* [~] The mode chooser's title and Close never showed on any phone (nested navigation stacks); fix written, UI test running.
* [x] H27 one input queue (980c9cb5). Needs a live host: password with the Touch ID dialog up, command-drag, stop with a
  key held, a window on another desktop, the lock screen shortcut, clicks over the relay applied once.
* [~] H25: sealing out of the streamer's lock (b98a0f28); a false "no frames" failure on a still screen fixed (with
  NoFramesVerdict). The state machine is NOT wired: `CaptureLifecycle` and 25 tests are parked in
  `docs/plans/resume-tools/h25-capture-lifecycle/`. Order to wire it: (1) beside today's code, logging disagreements,
  run live; (2) move start, stop and rebuild to its effects; (3) move the timers. Settle first: a result per switch
  request when queued switches collapse; when the choice is forgotten; `mustRestart` decided when the start runs.
* [ ] `LandscapeRailTests/testTheWheelStaysOnTheScreenInLandscape` fails (424 against 400): with the accessibility agent.
* [~] C19a then R27: running.

## State 2026-12-28 18:55

* [x] Mode chooser title and Close (09bb9ff8). Phone has e7beb9bb, without it.
* [x] C19a (08e77a8c). Left: app state nothing writes any more (`pathLatencyMilliseconds`, `pathLatencyIsDirect`,
  `datagramCounts`, `datagramLoss`, `parityGroupAsked`, `videoTransport`, `adaptParity`), two unused strings, the untrue
  note "Still no picture, opening a new video connection". Auto quality never sees loss, and never did.
* [x] R27 one UDP socket (ef6a2d02). Not on a real network yet: LAN, relay, direct IPv6, leaving Wi-Fi, quitting the host.
* [?] `VideoDatagramSocket`, `VideoDatagramLane`, `RelayTunnel`, `RelayControlBridge` have no reachable production user:
  delete them, or keep? Owner's decision.
* [~] New, reported by the owner: the picture is blurry for the first 10 to 15 s (18:44 session, relay). The governor cut
  to 400 kbps on the first keyframes while the link delivered 5 to 16 Mbit/s. Fix and tests under way.
* [~] H30, H26 running. [~] Accessibility audit: final test run.

## Stopped here, 2026-12-28 19:50

The owner said "we all done": no more waves are started. Pushed to GitHub at a2a3a4a4. Mac runs build 202612281 from it,
the phone has it installed (locked, not yet seen launching). Relay and site NOT deployed.

* [x] Blurry start (8e820de9). [x] H30 (f4f6791b). [x] H26, contained part (c4e104fe); the rest is listed below.
* [x] Accessibility and text size audit (c2b5448a, 8f1a0a23, fd229331, a2a3a4a4).
* [ ] H26 rest, in order: screen watch on notifications; resource sampling; front window title; display mode changes off
  main; terminal reads inside the debounce.
* [ ] Failing before this work too: `OnboardingShotTests`, both `TourFlowTests`; on the SE only
  `DockAppTouchTests/testAHoldSlidOntoACardRow...`, `ReceivedFileTests/testTheCardSitsUnderTheBar...`.
  Unstable: `LandscapeRailTests/testATapOnTheStickClicksAfterADrag`.
* [ ] Two RemoteCore session tests failed once in a full check under heavy load, then the whole suite passed (1908).
* [ ] Every other open item above stays open, the rewrites included.


## Swift check on GitHub fixed, 2026-12-28

Swift 6.3.3 never finished compiling `LateHandler.swift` (a `withLock` closure returning the generic handler). Fixed in 25002bc0 by locking by hand in two private functions; behaviour unchanged. All three suites passed on the throwaway branch `ci-swift-hang` (run 52368720185), which is now deleted. RemoteCore locally: 1908 passed. The Mac build 202612281 and the phone build predate this commit, with the same behaviour.

New App Store set, English iPhone, waiting for the owner's opinion: `marketing/appstore/frame_story.py`, `copy_story.json`, `raw/story/en`, output in `out/story/en`. Not committed, not uploaded. Next: other languages and iPad.
