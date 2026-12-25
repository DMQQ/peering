# Android parity: the live session screen

Target: the current iOS working tree (uncommitted changes included). This replaces the session part of `docs/plans/android-session-parity.md`, which describes the old iOS design (joystick, pointer row, Back and Enter buttons). Where the two disagree, this file wins.

## Rules for the implementer

1. When this file is silent, read the cited iOS code. Do not guess.
2. Keep iOS layout, numbers and behaviour. Use Android controls: Material menus, dialogs, switches, sliders, ripples, system back, window insets, tonal surfaces (`sessionSurface`) in place of glass.
3. Say "computer" where iOS says "Mac" in user text. Keep existing host platform wording (Ctrl, Shift, Alt on Windows).
4. Every new string goes into every `res/values*` locale (`StringResourcesTest`).
5. Pure decisions go in `core:session` with tests. One main type per file, files under about 300 lines. No em or en dashes anywhere.
6. Colours: white opacities plus the one state blue. No glow. Cards are filled, not outlined, except where an item says outlined.
7. A wire change must work with older hosts: optional fields and capability guards only.

## Path prefixes

1. `A/` = `apple/Peering/`
2. `K/` = `apple/PeeringKit/Sources/PeeringKit/` (tests in `apple/PeeringKit/Tests/PeeringKitTests/`, port their cases)
3. `C/` = `apple/RemoteCore/Sources/RemoteCore/`
4. `W/` = `android/core/wire/src/main/kotlin/pl/dmq/peering/wire/`
5. `S/` = `android/core/session/src/main/kotlin/pl/dmq/peering/session/` (put new pure types in a new `S/screen/` package)
6. `R/` = `android/app/src/main/kotlin/pl/dmq/peering/feature/remote/`

Units: iOS points map to dp.

## Phase 0: wire and pure logic (no UI, can run in parallel)

### [x] 1. Wire: host settings, raise app, file search
Done. Host settings reports are not readable over QUIC yet, see work.md W1.
(a) Add:
1. `HostSettings` with all optional fields: captureResolution (String: full, threeQuarter, half), captureFrameRate (Int), captureCodec (hevc, h264), screenScale, screenScaleSteps (Int), keepMacAwake, keepAwakeOnBattery, keepAwakeScheduleEnabled (Bool), keepAwakeStartHour, keepAwakeEndHour, wakeScheduleHour (Int), keepRunningWithLidClosed, lidCloseRuleInstalled, sleepNow (Bool). Add `applying(patch)`: merges only resolution, rate, codec, scale, keepMacAwake, onBattery, scheduleEnabled, start, end. Lid and sleep are never merged.
2. Command `setHostSettings(HostSettings)`: no coalescing, not critical, not user input, not blocked by mosaic.
3. Message kind `HostSettings(0x2F)` host to phone, JSON.
4. `ClientHello.readsHostSettings = true` (iOS sends null on a quiet connection).
5. `ServerHello.acceptsHostSettings`, `raisesApplications`, `searchesFiles`; also `supportsVirtualDisplayManagement` if missing.
6. Command `raiseApplication(bundleIdentifier, windowID?)`: critical, not user input. Only send when `raisesApplications == true`.
7. Terminal request `searchFiles(sessionID, query)` and event `fileMatches(sessionID, query, matches[{path, isDirectory}])`.
(b) `C/HostSettings.swift`, `C/RemoteCommand.swift:141` (and coalescing below it), `C/Framing.swift:110`, `C/Handshake.swift:46`, `C/ServerHello.swift:41`, `C/TerminalWire.swift:119`, `C/TerminalWire.swift:142`, `C/ClientSession+Connect.swift:220`, `C/ClientSession+Commands.swift:79`.
(c) `W/RemoteCommand.kt`, `W/RemoteCommandCases.kt`, `W/RemoteCommandCodec.kt`, `W/Framing.kt`, `W/Handshake.kt`, `W/TerminalRequest.kt`, `W/TerminalEvent.kt`, new `W/HostSettings.kt`; controller in `S/controller/` to surface settings and matches.
(d) Encode and decode vectors matching the Swift JSON shape for each new case; a hello without the new fields decodes; `applying` cases; an older host never receives the guarded commands.
(e) Vector tests green; no unguarded send.

### [x] 2. Stream choices and host settings in the session (needs 1)
Done with W1. Host settings reports are not readable over QUIC yet, see work.md W1.
(a) Stored phone choices: frame rate, codec, screen scale. On every arrival at ready (reconnect included), if `acceptsHostSettings`, send `{captureResolution:"full", captureFrameRate?, captureCodec?, screenScale?}` with unchosen fields absent. `refresh` sends an empty patch. `change(patch)`: remember rate, scale, codec; if ready and accepted, apply optimistically then send. `canChange` = ready and accepted.
(b) `K/PhoneStreamChoices.swift`, `A/Session/SessionModel+HostSettings.swift`.
(c) New `S/screen/PhoneStreamChoices.kt` on `ports/KeyValueStore`; controller.
(d) Patch omits unchosen fields; remember stores only the three; optimistic merge; nothing sent when unsupported.
(e) Tests green.

### [x] 3. Preferences
(a) Add: `pointerSpeed` (1, 1.5, 2, 2.5, 3; default 1), `showsAppActions` (lives in DockLayout, item 7), `suggestedActions` (default true), `showsPing` (false), `showsVideoStats` (false), `hasSeenLandscapeHint`. Keep hidesPanelAfterSelect (true), opensKeyboardForTextFields (true), zoomsToTextFields (true), asksHowToUse. iOS has no direct touch mode, observe mode or fill screen: stop reading `interaction` and `fillsScreen` (removal in item 10).
(b) `A/Remote/SessionSurface+Actions.swift:20`, `K/PreferenceKeys.swift`.
(c) `android/app/.../feature/settings/DevicePrefs.kt`, `SettingsStore.kt`.
(d) Defaults and round trip; old stored data still loads.
(e) Tests green. Settings tab rows are item 21.

### [x] 4. Pure pointer and stick logic
(a) Port:
1. `TrackpadEngine`: sensitivity 1.4, tap max movement 10, tap max 0.25 s, drag hold 0.3 s, travel uses one scale from pad width for both axes, position clamped 0..1, drag never left pressed.
2. `DragStick` (knob clamped to travel 30) and `StickZone` (within 30% of either side and at or below 45% of height; click buttons mirrored to the other side, level, fully on screen).
3. `PointerTravel.pointSize` (halve only when picture width over 2560).
(b) `K/SessionMode/TrackpadEngine.swift`, `K/DragStick.swift`, `K/StickZone.swift`, `K/PointerTravel.swift`.
(c) `S/screen/`. Reuse `feature/sessionmode/TrackpadGestures.kt` logic where identical instead of duplicating.
(d) Port `TrackpadTravelTests`, `DragStickTests`, `StickZoneTests`.
(e) Tests green.

### [x] 5. Viewport model
(a) Port `CanvasViewport`, keyboard lift, `CanvasGeometry`, `CanvasGestureRouting` and `PictureViewportMachine` (3 files). Constants: zoom 0.75..8; overscrollShare 0.5, ramp 0.5; underfit travel 80, range 0.5; fitted limit 1.01; spring responses settle 0.3, lift 0.34, caret 0.6; rest gap above a sheet 8 (keyboard bar: centred between safe top and bar); zoom reset goal 1.0 with pan 0. Lift: fitted = centre in free space or rest gap above a sheet; zoomed = min(covered, drawnBottom minus visibleBottom), never negative. Behaviours: lift held during a pinch; end of pinch adopts lift then settles into range; Apps sheet keeps the previous scene (picture does not move under it) until the next sheet reports; removing a cover keeps the drawn pan; follow, take over, resume and end caret follow.
(b) `K/CanvasViewport.swift:7`, `K/CanvasViewport+KeyboardLift.swift`, `K/CanvasGeometry.swift`, `K/CanvasGestureRouting.swift`, `K/PictureViewportMachine.swift:31`, `+Input`, `+Scene`, `K/PictureStill.swift`.
(c) `S/screen/viewport/`; `R/CanvasViewport.kt` (today 0.75..4, clamped to cover, no lift, no springs) is replaced; reuse `R/caret/SpringChase.kt`.
(d) Port `CanvasViewportTests`, `CanvasGeometryTests`, all `PictureViewportMachine*Tests`.
(e) Ported cases pass. UI wiring is item 9.

### [x] 6. Small pure types
(a) Port `LandscapeSideInsets`, `JustifiedRows` (shrink limit 0.74, stretch limit 1.25, target heights cycled), `PendingLaunches` (timeout 8 s; over when the app is shown or the source changed; `adopt`), `SideKeyChoice`, `SessionStatsReadout` (parts joined with " · "; "N ms", "N fps", "N kbps" or one decimal "Mbps").
(b) `K/LandscapeSideInsets.swift`, `K/JustifiedRows.swift`, `K/PendingLaunches.swift`, `K/SideKeyChoice.swift`, `K/SessionStatsReadout.swift`.
(c) `S/screen/`.
(d) Port the matching iOS tests; write stats and launch cases.
(e) Tests green.

### [x] 7. Dock model
(a) `DockLayout` (order, hidden set, custom shortcuts {id,label,keyCode,modifiers}, pinned apps per host {bundleIdentifier,title}, showsAppActions default true; stored under one key `dockLayout`; `arranged(builtIn)` applies user order, hidden and custom entries `custom:UUID`). `DockPaging.pages` (ceil count, page sizes differ by at most 1, order kept). `DockApplicationOrder` rows (computer's Dock order, then running not in Dock) and picks (running first, then usage count descending, then order). Per host app usage counter.
(b) `K/DockLayout.swift`, `K/DockPaging.swift`, `K/DockApplicationOrder.swift`, `K/DockPreferences.swift`, `K/ApplicationUsage.swift`.
(c) `S/screen/dock/`; absorb `R/dock/` picks logic.
(d) Port `DockLayoutTests`, `DockPagingTests`, `DockApplicationTests`.
(e) Tests green; old `R/dock` duplicate logic deleted.

## Phase 1: picture and pointer

### [x] 8. One finger moves the pointer (needs 3, 4)
(a) One finger pan moves the computer's pointer relatively (delta / zoom / video rect size, times pointer speed; absolute mouseMove; nothing pressed). Tap: move, down, up at the tapped point; a tap inside the lingering stick circle (diameter 104) clicks at the pointer instead. Every tap shows a ring: 40 diameter, fill white 0.3, border 2 white, scale 0.6 to 1 in 0.18 s, fade 0.25 s after 0.4 s. A tap first collapses an expanded pill (and still passes) and, with a non trackpad panel open, only closes it. Long press 0.4 s with 10 slop (medium haptic): portrait places the pointer under the finger, presses left and drags absolutely (text selection); landscape presses at the current pointer and drags relatively; lift releases. Two finger tap: right click at the point. Two finger drag: pans the picture if zoom over 1.01 when the gesture began, else scrolls (points times 2 pixels). Pinch zooms in all cases about the fingers with centroid pan; after a pinch, two finger pan stays suppressed until the fingers lift. Three or four finger swipe (40 minimum, longer axis wins) cancels other gestures: left and right step to the neighbouring desktop via switchToSpace (fallback switchSpace), up Control+Up, down Control+Down. Physical mouse: hover moves, scroll pans if zoomed else scrolls, secondary button right clicks. Gestures starting on chrome are ignored for their whole life (open panel counts, rails that slid aside do not); everything is blocked while connecting or confirming. Mosaic: tap opens tile, long press 0.4 s (12 slop) lifts and reorders, 3 s open watchdog.
(b) `A/Remote/SessionSurface+Gestures.swift:9`, `:173`, `SessionSurface+CursorDrag.swift:7`, `A/Remote/GestureSurfaceView+Handlers.swift`, `A/Remote/RemoteCanvas.swift:68`, `:101`, `:114`, `K/SessionMode/TrackpadSwipe+Commands.swift`.
(c) `R/RemoteCanvas.kt`, `R/RemoteCanvasPresenter.kt`, `R/PictureGestures.kt`; delete `R/DirectTouch.kt` and the direct branch.
(d) Presenter tests: tap, hold drag portrait and landscape, scroll against pan latch, pinch suppression, swipe commands, stick tap, chrome latch.
(e) Behaviour matches on the emulator; release is sent on cancel.

### [x] 9. Viewport on screen (needs 5, 8)
(a) Drive picture from the machine. Picture always fits (never fills). Inset 0.07 only in landscape without rail insets. Cover top = open sheet top (portrait only) or keyboard bar resting top (`canvas height` minus keyboard height minus bar height). Pan margin = chrome frames except panel and zoom pill, plus 16. Status bar backing in portrait: black safe area top plus 10 gradient. Caret follow: readable scale 0.75, edge share 0.28, jump share 0.05, delay 50 ms first, 0 while typing, 250 ms on a jump; visible top = max(safe top, pill bottom, tabs bottom); when released show "Follow cursor" (height 40) above the keyboard bar at the right. Freeze frame transitions for mosaic open and return; plain cross fade with reset to fit on a source switch; 3 s deadline.
(b) `A/Remote/SessionSurface+Viewport.swift:9`, `+Picture.swift:188`, `+CaretFollow.swift`, `+Transition.swift`.
(c) `R/CanvasView.kt`, `R/CanvasUiState.kt`, `R/RemoteCanvasPresenter.kt`, `R/caret/*`, `R/MosaicOverlay*.kt`.
(d) Existing caret and canvas tests updated to the machine; compare `R/caret/CaretFollow.kt` against `K/CaretFollow.swift` constants.
(e) Zoom to 8x, spring back from 0.75, picture rests above sheet and keyboard.

### [x] 10. Pointer glyph, drag stick, stick mouse; delete the joystick (needs 8)
(a) Pointer: arrow 25 white semibold, shadow offset 1.5,1.5; while anything is held: pinched hand in accent. Click ring at the pointer for clicks made from trackpad or stick (opacity 1 for 0.34 s, fade 0.25 s). Hidden in mosaic or not ready. Drag pill while drag locked or hold dragging: "Dragging" with hand icon, height 34, accent capsule, top 14.
Drag stick: a drag leaves a visual at its origin: diameter 104, knob 44, travel 30, fill white 0.10, stroke white 0.30 width 1.5, knob white 0.45. Shown only if not mosaic and (landscape or trackpad panel closed); in landscape only inside StickZone; not while hold dragging in portrait. Lingers 3 s after release (clicks restart it, not while a button is held).
Stick mouse (landscape only, mirrored side): 108 by 86, corners top 48 bottom 18, halves "Left click" and "Right click" hold the button while touched (a left press releases drag lock), 1 seam, wheel 20 by 48 capsule black 0.55, one notch per 12 travel, ridge gap 8, scales 1.3 with accent stroke while scrolling, haptics.
Portrait wheel: visible only when the stick is up or lingering and a panel or stick is present (or during the tour); leading 8; bottom = panel top plus 8 when the stick is up over a panel, else dock height plus 8.
Delete: Joystick, JoystickMath, PointerControls, pointer row, pointer column, Back and Enter pointer buttons, speed badge, `fillsScreen`, observe mode and its gauge.
(b) `A/Remote/SessionSurface+DragStick.swift:11`, `A/Remote/StickMouse.swift`, `K/DragStick.swift`, `A/Remote/ClickRing.swift`, `+Picture.swift:136`, `+CursorDrag.swift:42`.
(c) `R/CursorGlyph.kt`, new `R/DragStick.kt`, `R/StickMouse.kt`, `R/ScrollWheel.kt`; delete `R/Joystick.kt`, `R/JoystickMath.kt`, `R/PointerControls.kt`, `R/ChromeMetrics.kt` joystick values, `R/SessionScreenState.kt` speed fields, `WheelAndJoystickTest.kt` joystick part.
(d) Stick visibility and linger policy as pure functions.
(e) No joystick anywhere; lint and tests green.

## Phase 2: chrome

### [x] 11. Floating panel and trackpad panel (needs 4, 9)
(a) Panels: shortcuts, trackpad, clipboard, apps (sources), plus files. Remove the in session settings panel. Portrait: panel and dock form one connected surface (top radius 22 with panel, 35 without, 1 divider white 0.12), content slides down under the dock and is clipped, reveal blur 14, scale 0.94, offset 28 (skip blur below API 31). Landscape: floating, max width 520, side margin 10, radius 22, bottom 8. Handle 38 by 5 white 0.32 in a 20 row; tap closes; drag down follows, up rubber bands (limit 36, factor 0.55); close when predicted travel over 90 or travel over 60; springs 0.34/0.9 close, 0.38/0.78 return. Max height: landscape available minus 60; portrait available minus 138, minimum 140. Opening a panel closes the keyboard; keyboard closes the panel. Rotating to landscape closes the panel. System back closes it.
Trackpad panel (no drag handle, 10 spacer, does not block keyboard auto open): action row (horizontal scroll, spacing 6, capsules min height 40, padding 18, icon 14): Dragging (toggle drag lock; accent and 0.22 fill when on), Tab, Enter, Copy, Paste, Undo. Below, spacing 6: portrait adds a scroll wheel (height 228, outlined) left of the pad; pad height 228, radius 22, outline white 0.14 width 1, dot field with ripple on taps only. Padding horizontal 10, bottom 10. Pad: relative move (travel from pad width, times 1.4, times pointer speed; absolute mouseMove while dragging), tap left, two finger tap right, two finger scroll (pans picture when zoomed), pinch zoom anchored on the pointer, pinch pan, tap hold 0.3 s drag, three finger swipe. Trackpad is due when portrait, not dismissed, no panel, no keyboard, not mosaic, not immersive, ready: it opens on first portrait arrival and returns after another panel or the keyboard closes. The dock Trackpad button toggles the dismissal. Drag lock is released when the panel leaves the trackpad or the screen disappears.
(b) `A/Remote/SessionSurface+FloatingPanel.swift:9`, `:53`, `:229`, `+Controls.swift:120`, `+PointerPad.swift:8`, `+TrackpadActions.swift:7`, `:41`, `:61`, `A/Mode/RemoteDockPad.swift`, `A/Remote/SessionSurface.swift:99`.
(c) `R/FloatingPanel.kt`, `R/PanelTransition.kt`, `R/ChromeState.kt` (add TRACKPAD, drop SETTINGS), `R/SessionScreenState.kt`, `R/RemotePanels.kt`, new `R/TrackpadPanel.kt` reusing `feature/sessionmode/RemoteDockPad.kt` and `DotField.kt`; delete `R/SessionSettingsPanel.kt`, `R/SettingsPanelSections.kt` after checking every setting in them has a home (item 21 or the Settings tab).
(d) Trackpad due and dismissal state machine; close threshold; ceiling.
(e) Matches in portrait and landscape.

### [x] 12. Dock (needs 3, 7, 11)
(a) One row, horizontal pager, height 70, radius 35, width 96%. Edge chevrons on a black gradient (0.22, 0.08, 0), width 38, when more pages exist. Columns = max(5, min(cells of 60 that fit in width times 0.96 minus 8, portrait control count)). Controls, groups: [Apps, Keyboard, Trackpad, Clipboard, Files, Shortcuts], [Esc, Tab, Return, Delete, Mission Control], [Left, Up, Down, Right]; custom shortcuts show chord and label. Remove Spotlight, Mode and Settings from the dock. Mission Control only on a Mac host and never when streaming one window or app (source not a display and not mosaic). When the apps page exists, Apps and Keyboard leave the later pages. Order comes from DockLayout. With showsAppActions, the current app's actions are inserted after the first group's visible tools. Pages balanced; app page first; cells share width equally. Hidden while the keyboard is up.
(b) `A/Remote/SessionSurface+Dock.swift:26`, `:98`, `:111`, `:183`, `:208`, `A/Remote/DockControl.swift:6`.
(c) `R/SessionDock.kt`, `R/DockPages.kt`, `R/DockPager.kt`, `R/DockGroups.kt`, `R/DockControls.kt`, `R/DockPageHint.kt`, `R/DockPagingHint.kt` (remove hint if iOS has no equivalent).
(d) Visible controls per host, source and layout; column count; update `DockGroupsTest`, `DockPagingTest`.
(e) Order and pages match iOS for the same catalog.

### [x] 13. Apps page in the dock and the windows card (needs 1, 6, 12)
(a) First page: 6 columns: up to (columns minus 2) apps, then a 1 by 26 divider (white 0.16), Apps and Keyboard buttons. Pinned apps (in order, paged) replace the picks. Icon 40; accent ring 3 (radius 40*11/42) when it is the requested app; running dot 4 white 0.75; spinner while launching; tap switches or launches; disabled while launching unless on screen.
Long press 0.35 s (medium haptic) opens a card above the dock; the finger may slide onto a row and lift to pick it (selection haptic per row). Card width 300, padding 16, tip pointing at the icon, clamped to the screen with 8 margin; header icon 28 and title; horizontal row of window thumbnails 128 by 80, radius 10, with captions, or "No open windows"; tap selects the window and closes. Actions, rows min 40, destructive ones after a divider: "Bring up" (running and raisesApplications; shows the main display first if a window is cast), "Open", "New window", "Close all windows" (confirm), "Quit app" (running and quitsApplications, confirm). Refresh thumbnails on open. Scale 0.92 from the tip, about 220 ms. Backdrop black 0.5; status pill at 0.4 and untouchable; tap or panel change closes. Replaces the current DropdownMenu (Minimise, Close, Kill).
(b) `A/Remote/SessionSurface+DockApps.swift:8`, `:45`, `:67`, `A/Remote/DockAppWindows.swift:7`, `A/Design/SlidePick.swift`, `A/Session/SessionModel+AppActions.swift:23`, `A/Session/SessionModel+AppLaunch.swift:24`.
(c) `R/dock/*`, new `R/dock/DockWindowsCard.kt`.
(d) Action list per capability; launch pending; slide pick ignores the row the finger started on.
(e) Card and slide to pick work on the emulator.

### [x] 14. Dock editor (needs 7, 12)
(a) Screen "Dock": section "Buttons": drag to reorder with a switch per button; custom ones deletable; "Add shortcut". Section "Apps on the first page": switch "Buttons for the app on screen"; pinned list reorder and delete; "Choose apps" (searchable alphabetical list of running and installed with checks; empty "Connect to a Mac to choose apps."); footer "Without picks, your Mac's Dock and running apps are shown."; destructive "Reset dock". Host = current, else first paired. Sheet "New shortcut": Name, switches Command (on by default), Shift, Option, Control; key picker (Return 36, Tab 48, Space 49, Delete 51, Esc 53, arrows 123 to 126, F1 to F12, a to z, digits, punctuation), default A; Cancel and Add; empty name takes the chord (order Control, Option, Shift, Command). Reached from the Settings "Session controls" card, row "Dock".
(b) `A/Settings/Dock/DockEditorScreen.swift:35`, `:76`, `ShortcutEditorSheet.swift:13`, `KeyChoice.swift`, `DockAppPickerScreen.swift:24`.
(c) New `feature/settings/dock/`; `SettingsRoute.kt`. Coordinate with whoever owns the Settings tab.
(d) Label from chord; editor edits round trip.
(e) Changes show in the live dock at once.

### [x] 15. Status pill and expanded card (needs 2, 3, 6)
(a) Top bar, spacing 5, top 8, horizontal 6: lock button, pill, search button, "Back to the mosaic" (when possible, accent), "Close the mosaic", terminal button (badge of running count, orange when attention). Round buttons 48, icon 17, badge 10 text min 15. Side buttons hide while expanded. Width cap min(460, available minus 124).
Closed pill: height 56, computer avatar 38, name, one marquee detail line ("Reconnecting…" caution, or slow label caution, or source title max 220, plus path chip and optional stats), chevron in a 30 circle white 0.12, padding start 10 end 13 vertical 8, radius 30. Avatar: wallpaper blurred with black 0.3 (else white gradient 0.22 to 0.08), computer drawing at 0.3 of size, border white 0.22, status dot 11 with black 0.7 ring at bottom right. Dot: caution when reconnecting or poor latency, green when streaming, red otherwise. Tap expands; drag down over 24 opens search.
Expanded: width available minus 16 (portrait), radius 26, auto collapse 2.5 s, refresh host settings on expand, dim 0.5 behind (tap or drag closes), content fades in 0.22 s after 0.1 s. Content, spacing 14: header (avatar 40, name, source title); four info tiles: Connection (path or "None"), Ping ("N ms" or "-"), fps, bitrate (Mbps one decimal or kbps), not pressable; divider; screen size row (item 17); divider; 4 column grid, spacing 8: Mute/Unmute, Screenshot, "Reset zoom NNN%" (zoom over 1.01 only), Immersive, Lock, Darken/Restore, Connect (step away), Terminal (orange when attention), Mode, Mosaic (when possible); divider; hold to disconnect.
Hold button: height 46, radius 14, danger 0.12 fill, border 1 to 2; hold 0.5 s (30 slop) fills left to right; labels "Hold to disconnect", "Keep holding", "Disconnecting"; success haptic, then 450 ms, then disconnect. TalkBack activation disconnects directly. Removes the old View/Computer/Session/End rows, the leave dialog from the pill and the Quit button.
Immersive: hides chrome, closes panel; one 48 circle top right ("Show the controls") returns and restores the trackpad.
(b) `A/Remote/SessionSurface+Status.swift:47`, `:74`, `:111`, `+Chrome.swift:11`, `:18`, `+StatusCard.swift`, `+PanelInfo.swift`, `PanelInfoTiles.swift`, `+PanelTiles.swift:5`, `HoldToDisconnectButton.swift`, `MacAvatar.swift`, `+Connection.swift:18`, `+StatusControls.swift:92`, `:166`.
(c) `R/SessionStatusBar.kt`, `R/StatusPill.kt`, `R/StatusRows.kt`, `R/StatusTitle.kt`, `R/StatusPillPresenter.kt`, `R/TileControls.kt`, new `R/ComputerAvatar.kt`, `R/HoldToDisconnect.kt`.
(d) Tile list per state; dot and slow rules (`SessionOverlayStateTest`); hold progress; collapse timer with fake clock.
(e) Matches both orientations.

### [x] 16. Lock menu and sleep (needs 1, 15)
(a) Lock button tap opens a menu (today: tap locks): "Lock screen", "Restore display brightness" or "Dim displays", and destructive "Sleep" only when host settings can change. Sleep confirms: title "Put the computer to sleep?", button "Sleep", text "This ends the session, and the computer cannot be reached until something wakes it." then send `{sleepNow:true}`. Icon is a filled shield in accent while dimmed. In landscape the same control is in the avatar capsule with caption "Lock".
(b) `A/Remote/SessionSurface+StatusControls.swift:11`.
(c) `R/SessionStatusBar.kt`, `R/LandscapeChrome.kt`, `R/RemoteDialogs.kt`, `R/RemoteActions.kt`.
(d) Menu items per capability and state.
(e) Sleep sent only after confirm.

### [x] 17. Screen size slider in the card (needs 2, 15)
(a) Shown only when host settings can change and `screenScaleSteps > 0`. Material slider with integer steps 0..steps, small and large text icons at the ends, sends only on release, label "Mac screen size" in computer wording. While held, the card does not auto collapse.
(b) `A/Remote/SessionSurface+ScreenScale.swift`, `ScreenScaleSlider.swift`.
(c) New `R/ScreenScaleSlider.kt` (reused by item 21).
(d) Visibility rule.
(e) Moving it changes the computer's screen size on release.

### [x] 18. Portrait and landscape layout (needs 10, 12, 15)
(a) Portrait: status bar top; computer tabs below (item 27); tray (dock plus panel) at the bottom flush with the nav inset; no pointer row, Back or Enter; keyboard up hides tray and wheel. Landscape, left column top: status capsule width 54 (avatar 46 radius 14, Lock, Mosaic, Close, Terminal with captions, label height 44 or 50), 8 gap, app tray. Avatar tap morphs into the card: width 340, height min(max(content,340), available minus 16), radius 26, scrolls, no auto collapse. App tray: running apps, icons 46, accent ring 3 when on screen, window count badge over 1 (9 bold, accent, min 14), tap switches, long press menu (app name section, window list or "No windows open", app actions); max height max(2 icons, available minus status height minus 24).
Right rail: Apps, Keyboard, Return then 3 app keys with captions (long press "Back"), Shortcuts, Clipboard, Copy, Paste, Undo, Cut, Quit (confirms), Esc, Tab, arrows, Delete, Files; wheel below (54 by 112). Rail max height = chrome height minus 120 minus twice the extra inset. Rail metrics: width 54, button height 56 or 62, icon 21 or 23, caption 10, radius 18 or 27 (see `RailMetrics.swift`). Overflow: 30 fade and small chevrons. Rails slide off (width plus 120, alpha 0, untouchable) while the drag stick is shown. Picture is laid between rails using LandscapeSideInsets and display cutout insets (edge gap 16 where the cutout is not); no side insets in portrait or immersive. App keys: first is the app's key (player: Play; editor: Undo; terminal: Ctrl+C "Stop"; else Back) then suggestions without duplicates.
Foldables: iOS has a reserved strip layout with no Android equivalent; use the normal portrait or landscape layout by window size.
(b) `A/Remote/SessionSurface+Chrome.swift:54`, `+LandscapeChrome.swift:8`, `+LandscapeStatus.swift:9`, `+Controls.swift:69`, `:147`, `+ApplicationDock.swift`, `+RailsAside.swift`, `+DragStick.swift:14`, `RailMetrics.swift`, `K/SideKeyChoice.swift`.
(c) `R/PortraitChrome.kt`, `R/LandscapeChrome.kt`, `R/RemoteChrome.kt`, `R/RemoteRouteChrome.kt`, `R/ChromePolicy.kt`, `R/RailButton.kt`, `R/QuickAction.kt` (Ctrl labels on Windows).
(d) `ChromePolicyTest` updated: what shows per orientation, keyboard, immersive, stick.
(e) Screenshots of both orientations match.

## Phase 3: panels and overlays (parallel after items 11 and 12)

### [x] 19. Keyboard bar
(a) One row, radius 20, side margin 8, vertical 10 (8 landscape): scrolling [accent capsule "Done" with chevron down, height 40 (description "Hide keyboard"), mic, mode toggle (keys, shortcuts, function keys), divider 24, strip] plus a pinned Return at the right. Keys: esc, tab, four modifiers, arrows, home, end, pg up, pg dn (no Delete). Shortcuts: copy, paste, cut, undo, redo, select all, save, find, new tab, reopen tab, reload, suggested first with a sparkle mark. F1 to F12. Key height 40, 15 semibold, radius 10.
(b) `A/Remote/SessionSurface+KeyboardBar.swift:8`, `KeyStrip.swift:8`.
(c) `R/KeyboardBar.kt`, `R/KeyStrip.kt`.
(d) `KeyStripTest` updates.
(e) Matches.

### [x] 20. Shortcuts panel
(a) Padding 10, spacing 8; typed text preview while the keyboard is up; segmented sets [app name, "Suggested" (only with a suggestion context), "Shortcuts", "F1 to F12"], keys area max 208, grid adaptive min 76. With a modifier latched the sets are replaced by a combo picker (label plus "+ next key", 10 column ComboKeys, 6 column F1 to F12). Large modifier bar with hold support. Arrow cluster: esc and tab, delete and return (64 by 40) left, arrows (52 by 40) right. Function row: fn latch with icons brightness down, up, Mission Control, search, none, none, previous, play pause, next, mute, volume down, up. Suggested ranking is a heuristic, no model needed (`K/ActionSuggestionRanking.swift`).
(b) `A/Remote/SessionSurface+ShortcutsPanel.swift:6`, `ShortcutsPanel.swift`, `ComboKeyPicker.swift`, `FunctionKeyGrid.swift`, `ShortcutArrowCluster.swift`, `ModifierBar.swift`, `K/ComboKeys.swift`, `K/ModifierHoldRule.swift`, `K/SuggestedAction.swift`.
(c) `R/ShortcutsPanel.kt`, `R/FunctionKeyGrid.kt`, `R/ModifierBar.kt`; port ComboKeys, hold rule, suggestion ranking to `S/screen/`.
(d) Port their iOS tests.
(e) Combo send and suggested set work.

### [x] 21. Computer host settings card (needs 2; Settings tab)
(a) Card with footer: connected "Resolution, frame rate and screen size are yours: the Mac uses them while you are connected and goes back to its own afterwards. The rest change the Mac itself.", not connected "Connect to a Mac to change its power settings. Your own stream choices are kept and sent when you connect." Rows: Frame rate 30/60 fps; Video codec HEVC/H.264; "Mac screen size" value "Normal" or "+N" with slider (4 steps when unknown); switches "Keep Mac awake", "Also keep awake on battery", "Keep awake only on a schedule" with From and Until (defaults 8 and 20, "%02d:00"); "Keep running with the lid closed" (disabled unless the rule is installed or it is on; note "Turn this on once at the Mac first. It asks for a password there that cannot be typed from here."); "Daily wake" value or "Off, set at the Mac". Power rows at 0.5 alpha and disabled when not connected. Also in "Session controls": Dock, ask how to use on connect, pointer speed, open keyboard for text fields, zoom on text fields, suggested actions, close panels after selecting, show ping, show video stats.
(b) `A/Settings/SettingsTab+MacHost.swift:7`, `:54`, `:98`.
(c) `feature/settings/SettingsDeviceCards.kt`, `SettingsPresenter.kt`.
(d) Row enablement rules.
(e) Changes reach a real host.

### [x] 22. Clipboard panel
(a) Rows: this phone (actions Show when the text is unread, Send, Paste on computer), computer (Copy to phone), History, "Copy from screen". Keep existing image and history behaviour; compare row by row with iOS. Show exists on iOS to avoid its paste prompt; on Android reading the clipboard also raises a toast, so keep it. "Copy from screen" runs OCR on the current frame: Android has no built in OCR, ML Kit text recognition would be a new dependency and needs the user's approval; skip the row until then.
(b) `A/Remote/ClipboardPanel.swift:60`, `:80`, `:89`, `:95`, `A/Remote/ScreenText/`.
(c) `R/ClipboardPanel.kt`, `R/ClipboardRows.kt`.
(d) Which actions show for each phone and computer state.
(e) Matches except OCR.

### [x] 23. Apps panel (sources)
(a) Search "Find a display, application or window". Banners row: Mosaic ("Mosaic", "Pick several, and see them all at once", min height 92) or, in a mosaic, "Back to the mosaic" and "Add or remove windows"; add display banner when virtual displays are supported and none exist. Then: "Virtual Displays" (tiles and add tile); Screens: desktops of every screen in one justified grid (target height 97.5, gap 8, "Desktop N · here", pending 6 s, picking switches space and follows the display); window cloud: all windows in one justified flow, row heights cycling 112, 144, 96, 128, app icon in the caption (replaces per app sections); installed apps grid 4 columns (not running). Empty: "The computer has not sent its list of displays and windows yet." Tile room 6, selected scale 1.045, aspect bounds 0.4..2.5 (default 16/10), accent border 2. Keep the long press window controls and display rename. Watch thumbnails while open, refresh desktop previews every 4 s (not in immersive). Close after picking when the preference says so. Natural language search uses an on device model on iOS: Android keeps plain text filtering.
(b) `A/Remote/SourcesPanel.swift:81`, `+Banners.swift`, `+ScreenGrid.swift:21`, `+WindowCloud.swift:11`, `+Tiles.swift:106`, `+Desktops.swift:45`, `+VirtualDisplays.swift:10`, `+Mosaic.swift`, `K/JustifiedRows.swift`.
(c) `R/SourcesPanel.kt`, `R/SourceTiles.kt`, `R/SourceTile.kt`, `R/SourceSection.kt`, `R/DesktopsSection.kt`, `R/MosaicSection.kt`, `R/VirtualDisplaysSection.kt`, `R/SourcesInstalled.kt`, `R/SourceGrouping.kt`.
(d) Section content from a catalog; justified layout input.
(e) Matches with many windows and two screens.

### [x] 24. In session search (iOS Spotlight) (needs 1, 6, 11, 15)
(a) Opened by the search button or pill pull down; closes panel and keyboard. Card radius 24, max width 520, margins 12 and 8, scrim black 0.18, scale 0.92 from top with offset minus 20 (spring 0.32, bounce 0.18). Field "Search your Mac" (computer wording), focus after 200 ms, x clears then closes, back closes. List max 420; sections Recent, Apps, "Windows and desktops", Peering, Actions, Files; 5 per kind; score: prefix 0, word prefix 1, initials 2, contains 3, unmatched files 4; fold case, accents, width. Recents 8, stored `spotlightRecents`, shown for an empty query. Files: when `searchesFiles`, query length 2 or more, debounce 250 ms, open a browser scope first, ignore answers for an older query; else "Update Peering on your Mac to search files."; "No results". Rows min 44, icon 30, subtitle middle ellipsis; slide to pick when the list fits; keyboard Go opens the first.
Entries: running apps (subtitle "Running") then installed; windows; displays; "Desktop N" per space when more than one; agent chats (folder subtitle) and terminals; general actions (no Mission Control on Windows; Quit confirms), "Mac Spotlight" or "Start" macro, "Lock". Actions: running app opens through the app launch path; installed launches; window or display selects; desktop switches; chat or terminal opens it; action presses; file opens the folder or preview.
While an app, window or launch is awaited show "Opening X" capsule (height 44, top 72, spinner), at least 0.5 s, at most 8 s.
(b) `A/Remote/SessionSurface+DockShortcuts.swift:7`, `A/Spotlight/*.swift`, `K/Search/*.swift`.
(c) New `R/search/`, ranking and opening rule in `S/screen/`. Name it "Search" in UI.
(d) Port `SpotlightRankingTests`, `SearchOpeningTests`; entry building.
(e) Every entry kind performs.

### [x] 25. Zoom pill and window controls (needs 9)
(a) Zoom pill: when zoom over 1.01, not mosaic, panel none or trackpad, pill collapsed, not hold dragging: "NNN%" with reset icon, height 34 (touch 44), below the status bar plus 8, or just above the keyboard bar while typing; tap resets. Window bar: when a window or app source is cast, not mosaic, zoom 1.01 or less: above the window's top left (height 44, 34 discs, 44 touch): back "Back to the desktop" (first display), app name 13 semibold, close "Close window" only for a single window.
(b) `A/Remote/SessionSurface+ZoomPill.swift:5`, `+WindowControls.swift:7`, `:63`.
(c) New `R/ZoomPill.kt`, `R/WindowControlBar.kt` (neither exists today).
(d) Visibility and placement rules.
(e) Both work.

### [x] 26. Notices and overlays
(a) Stream paused: ready and no video for 4 s shows a notice card "Stream paused" with the video status, "Retry now" and "Disconnect" (not while the reconnect card shows). Notice card: height 172 (210 with route), max width 440, radius 32, dim 0.18, capsules 48. Host notice layer: black 0.72, icon 44, text from the notice code (copy strings from `A/Remote/HostNoticeText.swift:5`), locked case adds "Tap Unlock to type the password." and "Its lock screen is on the display, not in what you are viewing.", buttons "Unlock", "Enter password", "Show whole screen"; lifted by covered height; hidden while unlock or typing on a viewed locked display. Destructive requests confirm (quit front app, close windows, quit app). Reconnect: compare `stage/ReconnectingCard.kt` with iOS: both delay showing by 450 ms; iOS healthy hold is 300 ms, picture wait 4 s, finish hold 550 ms (Android has 1100: change to 550). Stages include "This network stopped reaching the Mac. Moving the session to Relay."
(b) `A/Remote/SessionSurface+Picture.swift:60`, `:74`, `SessionNoticeCard.swift:6`, `+Recovery.swift:6`, `:39`, `ReconnectingCard.swift`, `ReconnectingOverlay.swift:8`, `K/LinkRecoveryIndicator.swift`, `K/ReconnectChecklist.swift`.
(c) `R/unlock/HostNoticeCards.kt`, `R/PictureStatus.kt`, `R/RemoteDialogs.kt`, `feature/stage/*`, `S/recovery/*`.
(d) Paused timer; notice buttons per code; recovery stages against `LinkRecoveryIndicatorTests`.
(e) Each notice reachable with a fake model or test host.

### [x] 27. Several computers: tabs
(a) Only with two or more open sessions: a tab strip (dot: caution reconnecting, green ready, hollow otherwise), name, close with confirmation "The connection to it closes. The Mac itself is left alone, and the shells running on it keep running.", plus menu of closed paired computers. Switching keeps the others connected but stops their video. Android has no multi session support (`onStepAway` only leaves): this needs a controller change. Do it last and only after the owner of the connection area confirms.
(b) `A/Connection/SessionTabs.swift`, `A/Session/SessionModel+Sessions.swift:51`, `A/Session/SessionModel+Route.swift:14`.
(c) `S/controller/`, `ui/wiring/ControllerRemoteModel.kt`, new `R/SessionTabs.kt`.
(d) Switch, end, video off for hidden sessions.
(e) Two hosts stay connected.

### [x] 28. Landscape hint and coach tour (last)
(a) Hint once, portrait, 3 s: card max 290, radius 24, "Turn your phone", "The desktop fits better on its side.", button "Rotate" sets the activity orientation to sensor landscape (release it on leaving). If auto rotate is off (`Settings.System.ACCELEROMETER_ROTATION`) the request still rotates, so the iOS "Rotation is locked" state is not needed. Coach tour (ready, a frame shown, not connecting, hint closed): steps "Pointer and clicks" ("Tap to click right there. Drag to move the pointer, and hold first to drag things. Two fingers tap for a right click."), "Joystick and mouse" ("A drag leaves a joystick, and tapping it clicks. Sideways, a mouse joins it across the screen: hold its buttons, roll its wheel."), "Zoom and scroll" ("Pinch to zoom, two fingers to scroll, or to look around while zoomed in. Tap the percentage to reset."), "Dock and apps" (portrait "Touch and hold an app for its windows, and to bring it up on the Mac.", rail "Touch and hold an app for the list of its windows."), "Keyboard and trackpad" ("The keyboard and trackpad open from here. On the trackpad, Dragging holds the button down and three fingers switch desktops."). Android has onboarding pages only, no coach overlay: build one or confirm another area owns it.
(b) `A/Remote/SessionSurface+LandscapeHint.swift:7`, `LandscapeHint.swift`, `K/Tour.swift`, `A/Remote/SessionSurface+DragStick.swift:80`.
(c) New `R/LandscapeHint.kt`, tour overlay in `ui/kit`.
(d) Shown once; due conditions.
(e) Both appear on a fresh install.

## Already on Android (verify only, no detail)

1. [x] Sticky and latched modifiers, character keys, soft keyboard bridge, unicode and keycode modes.
2. [x] Dictation (`R/dictation/`).
3. [x] Caret follow and text field auto keyboard (constants checked in item 9).
4. [x] Unlock sheet and password notices (`R/unlock/`).
5. [x] Mosaic core: picks, overlay, reorder, hit testing (transitions in item 9).
6. [x] Virtual display add, remove, rename; desktops list; installed apps.
7. [x] Clipboard send, receive, history, images.
8. [x] Session mode picker (Screen, Remote, hub).
9. [x] Keep screen on, hidden system bars, cutout handling (`R/SessionWindow.kt`).
10. [x] Device orientation report and switch to space commands.

## Open decisions (not answerable from code)

1. OCR for "Copy from screen" needs an ML Kit dependency: approve or skip.
2. iOS has no direct touch or observe mode. 1:1 means Android drops both; confirm before item 8 if anyone relies on them.
3. Multi computer tabs (item 27) is a controller change that may belong to another area.
4. Coach tour ownership (item 28).
