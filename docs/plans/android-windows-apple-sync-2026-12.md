# Android and Windows: catching up with Apple (December 2026)

Companion to [android-and-windows.md](android-and-windows.md) and [android-and-windows-tasks.md](android-and-windows-tasks.md), which hold the
shared header (git hygiene, style, wire compatibility, testing policy, Android design rule). This file only adds what changed since.

**Where things stand (read from git, 2026-12-14).** Apple has had 278 commits since 2026-11-27, the day Android last changed. Windows last changed
2026-12-14 (relay notification limits). Both already carry protocol version 21 in code, but `docs/protocol.md` still says 20 and
`windows/crates/peering-net/src/mdns.rs` advertises `"20"`. Nothing below has been run on a device or a Windows machine by this plan's author: every
"missing" is from searching the sources and must be confirmed by task SYNC-001 before work starts on it.

## Rules for this sync

1. **Wire first, then behaviour, then looks.** A wire gap breaks a connection. A behaviour gap makes it worse. A look gap is only a look.
2. **No Apple change ships without a ledger line.** From now on a commit under `apple/` that changes the wire, a timing rule or a user-visible flow adds
   one line to the ledger at the bottom of this file (what, workstream, status). That is what stops a 278 commit gap forming again.
3. **Port the rule, not the code.** Where Apple moved a decision into `PeeringKit` or `RemoteCore` (route planner, picture identity, stall limits), the
   Kotlin and Rust versions are written from the Swift tests, and the same cases become their tests.
4. **Shipped builds stay compatible.** Optional fields only, capability flags before use, no version bump.

## Workstreams

Size S is one short session, M is two or three, L is a week of sessions. P1 breaks or degrades a connection, P2 is felt in daily use, P3 is polish.

### A. Wire and handshake (both platforms, P1)

| ID | Work | Size |
|---|---|---|
| SYNC-001 | Audit: for each workstream below, search both platforms and Apple, write the confirmed gap list into this file and drop lines that already exist | M |
| SYNC-002 | `docs/protocol.md` says 20, code says 21: update the document, the vectors and the mDNS advertised version; confirm Apple's Bonjour browse does not filter on it | S |
| SYNC-003 | New hello fields: the Mac's app, build and OS version (host side on Windows, read side on Android), the capability flags for wallpaper, file offer and password notice | S |
| SYNC-004 | `fileOffer` message: decode on Android behind the capability, Windows host sends none until WIN file send exists (WF-3) | S |
| SYNC-005 | Password prompt notice: decode on Android and show the "show whole screen" button; Windows host detects a UAC secure desktop prompt and sends it (the picture cannot show it) | M |
| SYNC-006 | Clipboard pieces on the QUIC control stream, not datagrams (anything over 16 KB was lost): Windows host and Android client | S |
| SYNC-007 | Stream description sent ahead of the catalogue, and the resend request when a ready session never got one: host side on Windows, client side on Android | S |
| SYNC-008 | One bounded decode helper for control messages that reports an oversized message as oversized, not as a version mismatch | S |

### B. QUIC transport (windows/peering-quic, android/quic, P1)

| ID | Work | Size |
|---|---|---|
| SYNC-010 | Every QUIC packet at 1200 bytes; choose BBR2 by name (larger packets froze paths that carried less) | S |
| SYNC-011 | Settle on a path quiche already validated instead of probing it again (a renewed relay mover waited for ever) | S |
| SYNC-012 | Trust only packets quiche decrypted; keep a repeated first Initial on its connection; cap the frames an unproven peer can make the host buffer; keep the phone's addresses for a later mover; share the host's addresses by kind | M |
| SYNC-013 | Relayed session falls back to the relay's TCP port when UDP pings to it go unanswered (phones on UDP-blocking networks) | M |
| SYNC-014 | Datagram path ping beside the control ping, so a stuck stream is told from a dead route | S |
| SYNC-015 | LAN picture bitrate floor of 3 Mbit/s with an upward probe from a stuck cut (host side on Windows) | S |

### C. Reconnect and liveness (Android client and the shared session logic, P1)

Port from `apple/RemoteCore` (`LatencyMeasurement.swift`, `CarryOverPolicy.swift`, `ClientSession+VideoWatch.swift`) with their tests.

| ID | Work | Size |
|---|---|---|
| SYNC-020 | Stall after 1.5 s of quiet, first-answer grace of 4 s, give up at 6 s, ceilings 8 s with pictures and 20 s without | S |
| SYNC-021 | Redial after an unanswered move: 1.2 s onto the relay, 2 s off the relay onto a direct path (added 2026-12-14) | S |
| SYNC-022 | Redial a session that never gets a stream description; ignore a lost network reported after the person hung up | S |
| SYNC-023 | Link recovery indicator: raised on the first stall, cleared only when a picture is back (or after 4 s of healthy answers), 450 ms debounce, 1.1 s finish hold | M |

### D. Connect and routing (Android, P2)

| ID | Work | Size |
|---|---|---|
| SYNC-030 | One route planner deciding menu, tap, relaunch and reconnect the same way, with the hotspot address chosen over Tailscale when the phone is the hotspot | M |
| SYNC-031 | Remembered Tailscale address: dial it with the pin, racing the relay, so a tailnet connects with no relay time left | M |
| SYNC-032 | Relay allowance kept honest: remaining time asked at every foreground, owed push forgets delivered, a spent allowance not asked again | S |
| SYNC-033 | Wallpaper of each Mac cached from the hello capability and used by the connecting screen | M |

### E. Session screen (Android, P2 then P3)

| ID | Work | Size |
|---|---|---|
| SYNC-040 | Connecting loader on the Mac's wallpaper: 1.5 s floor, waits for the first picture, animated error mark with a boxed message, relaunch with a session open opens on it | L |
| SYNC-041 | Reconnect screen as the same stage with real steps (path, Mac answering, handshake, picture), red Disconnect at the bottom, text under the name | L |
| SYNC-042 | Zoom rules: keep zoom across a resize of the same source and shape, reset on another source or shape, ease back to the fit at the tap that moves to another screen, window or desktop (`PictureIdentity` and its tests) | M |
| SYNC-043 | Sound from a short primed queue with a ceiling, late frames purged, audio paused while the Mac is muted | M |
| SYNC-044 | Slow ping from 200 ms; status dot coloured by the same rule collapsed and expanded | S |
| SYNC-045 | Dock: one row paging sideways, the Mac's Esc, Spotlight and Mission Control equivalents where they exist, last page filled, joystick ignoring the Mac's pointer reports while a finger is down | M |
| SYNC-046 | Modes named Control and View only everywhere; every key tap through one method that folds in latched modifiers | S |
| SYNC-047 | Files: Get file button, peek on long press, floating search and preview bars, a folder already on the stack is gone back to | M |
| SYNC-048 | Pairing: a sheet-style approval with the digits compared, session kept open while the person reads them, "Pair with a Mac elsewhere" disabled with a reason during a session | S |

### F. Windows host (P1 then P2)

| ID | Work | Size |
|---|---|---|
| SYNC-050 | A device joins the session list only once paired; the pairing session stays open while the digits are compared (the silence limit cut slow readers off) | S |
| SYNC-051 | Pairing approval as a native dialog with a countdown matching the 120 s limit | M |
| SYNC-052 | First connect captures the primary display, and a failed capture start falls back to the previous source or the main display, restarting when the record and the pipeline disagree | M |
| SYNC-053 | Push only to a phone connected or seen in the last day, and forget a token the phone asks to be forgotten | S |
| SYNC-054 | Mac advertised on the local network while a phone is connected, so it stays in that phone's Nearby list (mDNS) | S |
| SYNC-055 | Capture and session telemetry the way the Mac host reports it (starts, failures, frame health, source switches), so a phone with no picture can be traced | M |
| SYNC-056 | Send a file to the phone (tray drop and Explorer "Send to"), which needs SYNC-004 first | L |

### G. Verification (needs the user, P1)

None of Windows has run on a Windows machine yet (README says so), and Android has never been looked at against these changes.

| ID | Work | Needs |
|---|---|---|
| SYNC-060 | Build the Windows host on a Windows machine, run `cargo test --workspace`, run it | A Windows PC |
| SYNC-061 | Android debug build on a phone, connect to the current Mac host over LAN, relay and Tailscale | An Android phone |
| SYNC-062 | Interop run per workstream A, B and C against the current Mac host and the iPhone build | Both phones, the Mac |
| SYNC-063 | Walk the reconnect cases: Wi-Fi to cellular, relay to direct, Mac asleep, app killed with a session open | Both phones |

## Schedule

Dates assume sessions of a few hours on most days and the Windows PC and Android phone available from the week of 2027-01-04. Wave members
do not depend on each other and can run in parallel; a wave starts when the one before has its tests passing.

| Wave | Dates | Work | Exit |
|---|---|---|---|
| 0 | 2026-12-15 to 12-18 | SYNC-001, 002 | Confirmed gap list in this file, docs match code |
| 1 | 2026-12-21 to 12-31 | A (SYNC-003 to 008), B (SYNC-010 to 015), F: SYNC-050, 053, 054 | Both platforms connect to the current Mac and iPhone over LAN and relay in the in-memory and loopback tests |
| 2 | 2027-01-04 to 01-10 | C (SYNC-020 to 023), D (SYNC-030 to 033), F: SYNC-051, 052, 055 | Reconnect cases pass as session tests; **device run SYNC-060 and 061** |
| 3 | 2027-01-11 to 01-24 | E (SYNC-040 to 048) | Android session screen matches the iPhone's behaviour; **device run SYNC-062 and 063** |
| 4 | 2027-01-25 to 02-07 | F: SYNC-056, remaining P3, fixes from the device runs | A release candidate for each platform |

The loaders (SYNC-040 and 041) are the largest single items; they are scheduled early in wave 3 so the rest of E is not waiting on them.

## What I would not do yet

- Android home screen widgets and Live Activity equivalents. Apple's widgets changed several times this month and are still moving; port them after they settle.
- Anything in the Apple agent and terminal areas beyond what the wire above requires. This plan is connection, session and host parity.

## Ledger

One line per Apple change that needs a port, newest first. Format: `date | change | workstream | status`.

- 2026-12-14 | Redial two seconds after an unanswered move off the relay | SYNC-021 | todo
- 2026-12-14 | Slow ping from 200 ms | SYNC-044 | todo
- 2026-12-14 | Zoom kept across a re-encode of the same shape | SYNC-042 | todo

## Status, 2026-12-14 evening

Done and reviewed by an independent reader: SYNC-002 to 004, 006 to 008, 010 to 015, 020 to 023, 030 to 033, 040 to 048, 050, 052 to 054 (Windows host also: 005 notice code, 051 countdown on the existing approval card, 056 send logic and a tray picker). Android gaps closed in the app: route inputs, slow ping, picture identity, recovery consumed from core, relay time, file offers, password prompt, wallpapers, relay TCP fallback, path validation and path ping.

Not done:

- SYNC-051 as a native modal (an egui card with the countdown is accepted) and SYNC-055 (Windows has no telemetry sink at all).
- Windows did not send FrontmostApp frames at the time (done in the third round, below). The Explorer Send to entry, sending a folder from the tray and the wallpaper frame were done on 2026-12-16 (below).
- Nothing here ran on a Windows machine or an Android device: the Windows-only code (`cfg(windows)`) cannot compile on a Mac, and the relay TCP carrier has only run against a fake relay.
- Translations in the nine non-English locales were written by the agents and need a native check.

## Status, 2026-12-16: Windows host round

Ported to the Windows host (Rust). Status of each: done means written, unit and session tested on a Mac against fakes. Nothing ran on a Windows machine, and the Windows-only code is checked only by `cargo check -p peering-platform --target x86_64-pc-windows-msvc`. The `host` crate's Windows branches (`main.rs`, `ui/`, `services/windows.rs`) cannot be cross-checked at all.

- Wire, done: `ServerHello.quitsApplications`, `RemoteCommand::QuitApplication`, `NoticePayload.promptText` and `promptDisplayID`, `CaptureCatalog.dockBundleIdentifiers` and `runningBundleIdentifiers`, `RemoteCommand::is_keystroke`. All optional or flagged. Documented in `docs/protocol.md`.
- Force quit, done: `peering_core::application_quit` decides (never the shell, a system process or the host; a name must be an executable file name), `ApplicationControl` is the port, the Toolhelp and `TerminateProcess` adapter is `peering_platform::applications`. `quitsApplications` is advertised only when the adapter exists. A Windows "bundle identifier" is the executable file name in lower case.
- Running apps, done as a subset: `runningBundleIdentifiers` names the programs that have a window the host lists. Programs with no window are not named. `dockBundleIdentifiers` was left absent here and added in the second Windows round (below).
- Pairing takeover, done: the same phone key may replace its own pairing in progress, and the abandoned connection closes. A different phone cannot.
- Source gone, done: a window source that disappears falls back to the main display, and the choice is not forgotten if the display cannot start.
- Frame rate, done: Windows offers only 15, 30 and 60. A stored 120 reads as 60 (test added).
- promptText, skipped on purpose: a UAC prompt is on the secure desktop, unreadable from the user's session. The notice goes out without text.
- Caret rules, done: the Apple CaretProbe rules in `peering_core::focus::caret`, the UI Automation probe in `peering-platform/src/focus/sys.rs`. One sub-rule is not ported: skipping a probe point off the picture inside the probe loop, since the UIA thread has no transform. The caret is checked against the picture afterwards in core instead.
- Explorer Send to, done: installer task `sendto` writes a Send to shortcut that starts the host with `--send`. A second launch writes the paths to a spool folder next to the host's settings, signals the running host through a named event, and exits. The running host reads the spool and sends. `--send` parsing is tested (`host/src/send_to.rs`). With no host running nothing is sent.
- Folder send from the tray, done: a "Send a folder to the phone" entry opens a folder chooser (`IFileOpenDialog`).
- Wallpaper frame, done: a phone whose hello set `readsWallpaper` is sent one JPEG (at most 1000 pixels on its longest side) after it is authorised. Read through `WallpaperSource`, decoded by the Windows Imaging Component. A wallpaper that is not a picture file sends nothing. Session tests cover reading, not reading and no wallpaper.
- FrontmostApp frame, skipped here and done in the third round below.

Still not verified: all of the above on a real Windows machine, in particular the Send to hand-off, the folder chooser, the WIC decode and the force-quit adapter.

### Second Windows round, 2026-12-16

- dockBundleIdentifiers, done: `peering_platform::taskbar` reads the `.lnk` shortcuts in `%APPDATA%\Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar` with plain file access (the Shell Link parser is `taskbar/shortcut.rs`: the link info's local path, else the relative path string). `peering_core::taskbar_pins::pinned_programs` chooses and orders them behind the `TaskbarPins` port: only `.exe` targets, lower-case file name as the identifier, each program once, at most 30. Order is by each shortcut's write time, oldest first, because the taskbar's real order lives in the undocumented `Taskband\FavoritesResolve` registry value, which is not parsed. A pin the user dragged to a new place therefore keeps its old place. A pinned Store (packaged) app has no readable target and is skipped. The field is set only when the list is non-empty. Tested with fakes in core, the host session (`host/tests/taskbar_pins.rs`) and synthetic shortcut files in the platform crate; no real Windows taskbar was read.
- FrontmostApp, skipped here: the iPhone does read it for its suggested actions, and it was done in the third round below.
- promptText for a UAC prompt, not done: see the third round below for the reason.
- Code standards: `catalogue.rs`, `source.rs` (wire) and `ui/app.rs` were split by responsibility (`catalogue/{build,session,tests}.rs`, `source/{point,descriptor,catalog,tests}.rs`, `ui/{tray_actions,launch_requests}.rs`), with the old paths re-exported. The `needless_range_loop` clippy error in `files/checksum.rs` is gone.
- Not verified: the `ui/` split is Windows-only code that cannot compile on a Mac (the host crate needs `ring`); it moved whole functions and changed only imports and visibility, and the next Windows CI build is the check.

### Third Windows round, 2026-12-16

- FrontmostApp frame, done: a phone whose hello set `supportsFrontmostApp` is sent the program in front once it is authorised and again whenever it, or its window title, changes. `peering_core::ports::foreground::ForegroundSource` is the port and `peering_core::frontmost::FrontmostTracker` decides (only a change; never the host's own window, nothing for no window or one that names nothing). The adapter is `peering_platform::foreground::WindowsForeground` (`GetForegroundWindow`, then the owner's image path and the caption through the same two helpers the window list uses). The pump (`host/src/runtime/frontmost_pump.rs`) polls once a second, like the Mac's watcher, and only while a following phone is connected; it reads off the serving thread. `bundleIdentifier` is the lower-case executable name, `name` the window list's display name, `windowTitle` the caption. The Mac's 250 ms settle after an activation is not ported: a one second poll already folds a quick run of switches into one read. The wire type and the hello flag were already in `peering-wire`; the host now remembers the flag per session. Tests: core tracker, handshake flag, pump rules, and `host/tests/frontmost_app.rs` (connect, change, no repeat, late joiner, phone that did not ask, own window, host that cannot read). The Windows adapter is checked only by `cargo check -p peering-platform --target x86_64-pc-windows-msvc`.
- promptText for a UAC prompt, still not done, now with the reason. The earlier "unreadable from the user's session" is narrowed. A user process can open `consent.exe` and read its command line, but the public analyses of how AppInfo starts it give `consent.exe <pid of the AppInfo svchost> <size> <address>`: the PID is the service's, not the requester's, and the program name and publisher the dialog shows are in a block in the service's memory, reached through that address. Reading that block needs `PROCESS_VM_READ` on a SYSTEM service from a host that runs `asInvoker`, and its layout is undocumented. The foreground program at the moment the prompt appears would be a guess, which a security prompt must not show. So the notice is unchanged and no reader or port was added (it would have no source). Not run on Windows: the command line format comes from published write-ups, not from an experiment on a PC.
- Remaining on Windows from the items this round was asked to do: promptText as above.

## Status, 2026-12-31: critical fixes on both platforms

Apple as of `ae68d3c3`. Written and tested on a Mac: 3645 Android and 2363 Windows tests pass. Nothing here has run on a phone or a PC.

Android, done:

- A computer that is slow to send its screen gets 45 s, and three silent drops in a row end the redialling.
- Paths: a direct path has to earn a move, a silence is judged by its round trip, and a LAN or Tailscale session is carried onto the relay.
- Copied secrets are hidden and never kept. The clipboard history is sealed.
- Forgetting a computer asks it to unpair, now or when it is next on this network, and erases everything kept about it.
- Pairings, server keys and settings that cannot be read are never treated as empty or written over.
- Files on a server are saved through a second file. A frame is held to 64 KiB until the computer has proved itself.
- One plan standing, with an unknown state, drives the tour, the offers and the relay limits.

Windows host, done: chat queue and plan approval, the direct path echo, refusing phones while the paired list cannot be read, unpairing
from the phone, one phone at a time with takeover, the mark on copied secrets, a clean quit, repair data from measured loss, the current rate
governor, and spaced keyframes.

Known differences from Apple:

- Android asks for the relay route when the move starts, not ahead of it, so a carry costs one signalling round trip more.
- Handover reports are not sent, since Android has no analytics yet.
- After a carry the quality ceiling shown is the relay's, but the rate asked for changes only at the next quality change.
- Windows does not yet know spending caps, holding the queue at a cap, or the alert preference.

### To check on devices

- [ ] Android to the Mac: leave the Wi-Fi during a session. The picture returns over the relay without a new connection.
- [ ] Android: copy a password in a password manager on the Mac. The phone shows it as hidden and the history does not list it.
- [ ] Android: Forget a connected Mac, then an offline one. Each Mac stops listing the phone, the second once both are on one network.
- [ ] Android: finish the tour in aeroplane mode. It does not end on a paywall.
- [ ] Android: save a file on an SSH server and cut the network halfway. The old file is still whole.
- [ ] Windows: send two chat messages in a row from an iPhone. The second waits, then runs.
- [ ] Windows: start on the relay with the phone on the same network. The session moves to a direct path.
- [ ] Windows: connect a second paired phone. It is refused, and Take over moves the session to it.
- [ ] Windows: hold a key from the phone and choose Quit in the tray. The key is released and the phone redials at once.
- [ ] Windows: copy a password in a password manager. The phone shows it as hidden.
