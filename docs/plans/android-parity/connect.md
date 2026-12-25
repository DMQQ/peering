# Android parity: Connect, pairing, connecting, onboarding, paywall, Settings, widgets, notifications

Reference: the current iOS working tree (uncommitted changes included). Android last changed at `d4f27b3ef`.

## Rules for the implementer

- When a detail is not written here, read the cited Swift file. Do not guess.
- iOS paths are relative to `apple/`. Android paths `A/...` mean `android/app/src/main/kotlin/pl/dmq/peering/...`, `res/...` means `android/app/src/main/res/...`, `core/...` means `android/core/...`.
- Layout, order, sizes, timings and behaviour are 1:1 (pt = dp, font pt = sp). System chrome stays Android native: top bars, back, bottom navigation, switches, menus, dialogs, bottom sheets, share sheet, notifications, widget container.
- Design: `wiki/DESIGN.md`. One state blue, cards filled (white about 7%) not outlined, no glow.
- Strings: every user-visible string goes in `res/values*/strings_*.xml` for all 10 languages: en, de, es, fr, it, ja, ko, pt-rBR, ru, b+zh+Hans. Take translations from `apple/Peering/Localizable.xcstrings` and `apple/PeeringWidget/Localizable.xcstrings` (key = the English text). Substitute wording: iPhone becomes "phone", Face ID becomes the Android credential name ("fingerprint or screen lock"), App Store becomes "Google Play", Keychain becomes "Android Keystore", Lock Screen becomes "lock screen". Strings with a substitution need the same substitution in each language.
- "Glass" on iOS maps to a filled surface (white 7%) or the existing Android kit equivalent. Do not add a blur library.
- Logic goes in `core/session` or a plain Kotlin class with JUnit tests (fake clock, no sleeps). Composables stay thin.
- Do not add a Gradle dependency except where an item says so. No change to the protocol version.
- Each item is done only when it builds, its tests pass, and it was looked at on an emulator (compact phone portrait, plus landscape where stated).

## Already on Android (do not redo)

Connect header pieces (pears mark, wordmark, tagline), protection card, forget and rename dialogs, manual address sheet, relay device ID entry sheet, QR scanner, six code cells with shake, wake-on-LAN send, failure mark (`A/feature/stage/StageMarks.kt`), connecting floor 1.5 s, slow 12 s, finish 0.85 s and fade 0.34 s (`A/feature/stage/ConnectingCover.kt`), wallpaper receive and cache (`A/feature/stage/WallpaperFiles.kt`, `CachedMacWallpapers.kt`), reconnect checklist logic (`core/session/.../recovery/ReconnectChecklist.kt`), product IDs (`A/billing/PlayProducts.kt`), the five widgets' data pipeline and deep link gate, keep-alive service, Picture in Picture and background session settings.

## Order and file ownership (for parallel work)

1. Foundation, one agent, first: items 1 to 4.
2. Then in parallel, one owner per group (no shared files): Paywall (5 to 8), Connect tab (9 to 15), Settings (32 to 36), Widgets (37 to 40), Notifications (41 to 43).
3. Then: Pairing (16 to 19), Connecting (20 to 26), Onboarding (27 to 31).
4. Shared files `A/ui/FeatureWiring+Connect.kt`, `A/ui/ConnectTab.kt`, `A/ui/ConnectFlow.kt`, `A/ui/nav/*` are edited by one agent at a time: items 6, then 14, then 19, then 23.

---

## Foundation

### 1. [x] Mac drawing with exact proportions
- Behaviour: display aspect 1512:982; bezel 0.017 of display width; lid corners top 0.030, bottom 0.009 of lid width; screen corner = top lid corner minus bezel; base height 0.030 of lid width, width 1.055 of lid width, bottom corners 0.36 of base height; notch 0.092 of display width by 0.026 of display height, corner 0.013 of display height, black; scoop capsule 0.15 of base width by 0.55 of base height; lid black; base gradient #1C1C1F to #0B0B0D; 1 px hinge highlight (clear, white 20%, clear); scoop #060607; 0.5 min rim stroke (`rim = max(0.5, width*0.005)`); drop shadow black 62%, radius 26, y 16 on the large form.
- iOS: `Peering/Design/MacDrawing.swift:7-40, 101-176`, `Peering/Connection/MacThumbnail.swift:5-119`.
- Android: `A/ui/kit/DeviceFrames.kt` (`MacDrawing`, line 74).
- Tests: none (drawing).
- Done: side by side with the iOS preview, proportions match.

### 2. [x] Mac thumbnail with wallpaper
- Behaviour: drawing from item 1 at a given display width; screen shows that Mac's cached wallpaper, else gradient white 12% to 4%; offline: saturation 0, alpha 0.45; optional 9 dp status dot.
- iOS: `Peering/Connection/MacThumbnail.swift:5-119`.
- Android: new `A/ui/kit/MacThumbnail.kt`, uses `A/feature/stage/CachedMacWallpapers.kt`.
- Tests: none beyond existing cache tests.
- Done: thumbnail shows the wallpaper after one session with that Mac and after process restart.

### 3. [x] Connection progress math and step checklist
- Behaviour: `fraction(stage, secondsInStage)`: floors [0.08, 0.38, 0.68, 1]; while pending creep 0.7 of the gap to the next floor with time constant 1.5 s: `floor + (ceil-floor)*(1-exp(-t/1.5))`; last stage = 1. Checklist rows "Reaching your Mac", "Securing the connection", "Resuming the picture"; `reached` 0..3: index < reached done, == reached current, else pending.
- iOS: `PeeringKit/Sources/PeeringKit/ConnectProgress.swift`, `ConnectChecklist.swift`, `Peering/Remote/ConnectingSequence.swift:28`.
- Android: new files in `core/session/.../recovery/`.
- Tests: port the iOS PeeringKit tests for both (floors, clamping, monotonic, never reaches next floor, row states 0..3).
- Done: tests green.

### 4. [x] String resources for items 5 to 43
- Behaviour: new strings are added per feature file (`strings_paywall.xml`, `strings_stage.xml`, `strings_settings.xml`, `strings_widgets.xml`, `strings.xml`) by the owner of that item, following the Strings rule above. Remove strings whose UI is removed, in all 10 folders.
- iOS: the two `.xcstrings` files.
- Done: no hardcoded UI text; `lintDebug` reports no missing translation.

---

## Paywall and the gate (decided: same gate as iOS, no grandfathering because Android is unreleased)

### 5. [x] Purchase requirement and free trial in billing
- Behaviour: `requiresPurchase = entitlementHasBeenRead && no active plan`. Before the store has answered it is false. No grandfathering on Android. `freeTrialDays` = the subscription's free intro phase (days, or weeks*7), null if the account is not eligible (Play omits the offer). Prefer the offer that has a free phase; the displayed price is the recurring (last) phase. Trial buys that offer token. Debug builds only: a plan override (free or pro) for emulator testing, since Play Console products do not exist; a release build must not contain it.
- iOS: `Peering/Store/StoreManager+Access.swift:10-47`, `PeeringKit/Sources/PeeringKit/PurchaseRequirement.swift`.
- Android: `A/billing/PlayBilling.kt` (today takes `subscriptionOfferDetails.firstOrNull`, no free phase handling), `A/billing/BillingState.kt`, `A/feature/paywall/PaywallBilling.kt`, `A/ui/wiring/StorePaywallBilling.kt`.
- Tests: gate is false before first read, true when read and no plan, false with a plan; offer selection picks the free phase offer; trial days from P7D and P1W; no free phase gives null.
- Done: tests green.

### 6. [x] Gate every connect
- Behaviour: every new connection attempt (card tap, route menu choice, shortcut, pairing by any method, manual address, widget, notification, deep link, resume on launch) first checks `requiresPurchase`; if true it does nothing but open the paywall with reason Trial. Redials of an already live session are not gated anywhere iOS does not gate them (the check is at the top of `connect`, so follow it: every call into connect).
- iOS: `Peering/Session/SessionModel+Dial.swift:12`.
- Android: `A/ui/FeatureWiring+Connect.kt` (`connectPaired`, `connectPairedVia`, `startPairing`, `startPairingByAddress`, `openFromWidget`), put one check in front of `holder.connect`; `A/ui/ConnectTab.kt`, `A/ui/nav/*` to show the paywall.
- Tests: with gate closed, each entry point starts no session and requests the Trial paywall; open gate connects.
- Done: emulator with the free override cannot connect from any entry point.

### 7. [x] Paywall screen
- Behaviour: fixed page, scrolls only if it does not fit; order: hero photo (`PaywallHero`, min height 220, fills, bottom fade mask from 0.55 to 1), title display 34 (tracking -1.2) pulled up 48 over the hero, subtitle (subheadline), running low 6 dp bar (runningLow only), two plan cards, four benefits, footer note. Pinned bottom bar: renewal line, 54 dp accent buy button, then "Restore purchases" · "Privacy Policy" · "Terms of Use" (caption2, spacing 18). Side padding 20, spacing 20. No "Not now" button; dismiss by back or swipe. Default selection: subscription.
  - Plan cards radius 18, spacing 10, padding 16/14, 22 dp check circle, selected background accent 22% else white 7%. "Pro" (detail "%d days free, then monthly" or "per month"), "Lifetime" ("Yours to keep"), prices right.
  - Button: "Start %d-day free trial", "Continue with Pro · %s/mo", "Get Lifetime · %s".
  - Renewal line: "One payment. It does not renew." / "Then %s a month, until you cancel." (trial) / "Renews every month. Cancel any time."
  - Reasons and titles: trial "Try Peering free for %d days" or "Unlock Peering"; quotaExhausted "Keep going from anywhere"; upgrade "Connect from anywhere"; firstSession "Take it with you"; runningLow "Running low on relay time". Subtitles: copy exactly from `PaywallView+Reason.swift:45`; trial with days adds "%d days free. A reminder on day %d, if notifications are on." where reminder day = trialDays-2 (only if trialDays > 2).
  - Benefits (accent icon width 34, spacing 14): globe "Reach your Mac from any network, with no daily limit"; terminal "Run terminals and coding agents"; folder "Move files between your phone and Mac"; lock "Encrypted end to end, no account".
  - States: loading ("Contacting Google Play…"), pending purchase, unavailable ("Prices could not be loaded" plus body and "Try again"), restore found nothing ("No purchases to restore on this account.").
  - After purchase: thank you view: photo `OnboardingDesk` 430 dp tall with bottom corners 36, scale 1.12 to 1 in 1.2 s, 48 dp check badge bottom right; "You are on %s." display 34, plan tagline, benefits, button "Start using Peering", "Questions or suggestions? support@getpeering.app".
  - Legal links: `https://getpeering.app/privacy`, `/terms`.
- iOS: `Peering/Store/PaywallView.swift:5-109`, `PaywallView+Sections.swift:6-187`, `PaywallView+Reason.swift`, `PaywallHero.swift`, `PaywallBenefits.swift`, `PlanOfferList.swift`, `PlanOffer.swift`, `Peering/Onboarding/ThankYouView.swift`.
- Android: rewrite `A/feature/paywall/PaywallScreen.kt`, `PaywallHeader.kt`, `PaywallRoute.kt`, `PaywallPresenter.kt`, add Trial to the reason type; drawables `paywall_hero.jpg`, `onboarding_desk.jpg` (item 27 copy list). Remove the free "start using" option (`freeChosen`) from `A/feature/onboarding/PlansSection.kt`.
- Tests: title, subtitle and button label per reason, plan and trial eligibility; reminder day.
- Done: all five reasons render in previews; purchase states reachable with a fake billing.

### 8. [x] Trial reminder and allowance spent sheet
- Behaviour: after a subscription purchase with a trial, if notifications are allowed, schedule one notification at start + (trialDays-2) days: "Your free trial ends soon" / "Two days are left. Cancel in Google Play if you do not want to be charged." No schedule for trials of 2 days or less. Allowance spent sheet: "Your free relay time is used up", detail, "See the plans", "Not now" (verify against iOS and keep Android's existing screen if it already matches).
- iOS: `Peering/Store/TrialReminderScheduler.swift:6-24`, `PeeringKit/Sources/PeeringKit/TrialReminder.swift`, `Peering/Store/AllowanceSpentView.swift`.
- Android: new scheduler in `A/background/` using `AlarmManager` inexact alarm (no new dependency), manifest receiver; `A/feature/paywall/AllowanceSpentScreen.kt`.
- Tests: fire time; none for 2 days.
- Done: tests green; a debug trial of 3 days schedules the alarm (`adb shell dumpsys alarm`).

---

## Connect tab

### 9. [x] Screen structure, header, navigation
- Behaviour: scrolling column, spacing 20, sides 18, bottom 36. Order: header, notice cards, first pairing card (only with no paired Mac), "Your Macs", security card. The old "one card with Nearby / Another network / Trusted" layout is removed. Header: left aligned, height 202, top 12; pears image 72, gap 16; wordmark 60 sp tracking -2.2; tagline "Your Mac, from anywhere." subheadline muted, top 6. Sections fade in 0.3 s ease out on the first show per process (50 ms delay). Top right "+" button labelled "Add a Mac" opens item 16. Presence refresh every 20 s while visible.
- Bottom navigation: iOS has exactly Connect, Servers, Settings. Android has Connect, Servers, Sessions, FAQ, Settings (`A/ui/nav/PeeringDestination`). BLOCKED on the user: removing Sessions and FAQ is required for 1:1, recommended, but removes Android features. Do the rest without it.
- iOS: `Peering/Connection/HostPickerView+HomeTab.swift`, `+HomeHeader.swift:8-128`, `HostPickerView.swift:7-30`.
- Android: `A/feature/connect/ConnectScreen.kt`, `ConnectHeader.kt`; delete `NearbySection.kt`, `PairedSection.kt`, `RemotePairingEntry.kt`, `HostRowCard.kt` after items 10 to 13.
- Done: matches iOS order on emulator.

### 10. [x] One Mac list and Mac cards
- Behaviour: order: active paired, then reachable paired, then unpaired nearby, then unreachable paired. Section label "Your Macs" (laptop icon) with a 28 dp circular refresh button (spinner while searching again for 1.2 s or while no hosts; disabled then; description "Search again"). Spacing 12; new rows fade with 8 dp rise; reorder animated. Under the list: empty state (36 dp outlined circle icon, browse status footnote) else browse status caption; keep Android's not-on-Wi-Fi notice where iOS shows "Local Network is off".
  - Card: radius 26, filled; wallpaper (decode max 900 px) blurred 18 (API 31+, plain scrim below) at 60%, black 48% (66% and saturation 0 offline). Column spacing 14, padding 16 plus footer 56 for paired: thumbnail display width 216 (no dot), top 8; name display title, max 2 lines, shrink to 80%; 10 dp dot (hidden offline; blue connected, green online) and detail footnote medium 1 line (blue if connected else white 75%); optional tag capsule black 50%, caption2, padding 8/3.
  - Detail: if two paired share a name, first 8 of the ID; active "Connected via LAN" / "Connected via Relay" plus " · tap to go back" when not on screen; "Nearby · tap to connect"; "Online · tap to connect"; not registered "Not reachable" / "Not reachable · last used %s"; unknown: "Relay unavailable · connect over LAN" / "Last used %s" / "Not nearby · will try relay" / "Not nearby · LAN only". Unpaired: "Nearby · tap to pair", tag "UPDATE" and disabled when protocol is incompatible.
  - Press scale 0.98. Tap connects and records the card and thumbnail bounds for item 23 (no origin if already active). Disabled when another session is busy and this is not the active one. Small spinner bottom right while waiting for this host.
- iOS: `PeeringKit/Sources/PeeringKit/MacList.swift`, `Connection/HostPickerView+HomeCards.swift:10-108`, `+HomeRows.swift:10-163`, `MacCard.swift:4-85`.
- Android: new `A/feature/connect/MacCard.kt`, `MacList.kt` (replaces `HostOrdering.kt`), `ConnectUiState.kt`, `ConnectPresenter.kt`; last used time needs `sessionRecords`.
- Tests: ordering (all four groups, active first, paired not duplicated as nearby); detail string choice for every branch.
- Done: tests green; emulator shows cards.

### 11. [x] Card menu
- Behaviour: button top right of the card (padding 16). Section "Connection": "Connect via LAN", "Connect via Relay", "Connect via Tailscale" (each enabled only when that route is offered and nothing else is busy), wake row ("Wake Mac on LAN", or "No MAC address on file yet."; enabled only when not reachable). Then "Rename…", "Forget Saved Password" (only if one is saved), "Forget" (destructive). Rename dialog text "The new name is only used on this device. The Mac keeps its own name.", field "Name". Forget dialog "Forget this Mac?" / "This Mac will be removed from Trusted Macs. You can re-pair it at any time."
- iOS: `+HomeRows.swift:10-163`.
- Android: `A/feature/connect/HostMenu.kt` (add Tailscale using `tailnetAddresses`, saved password removal using `core/session` unlock storage), `ConnectVia`, `FeatureWiring+Connect.kt` `connectPairedVia`.
- Tests: enabled state per route availability; Tailscale target uses only the tailnet address.
- Done: each entry works.

### 12. [x] Card shortcuts and resume last activity
- Behaviour: row under each paired card (spacing 8, padding 12): three 44 dp buttons Agents, Terminals, Files (icon and title), press 0.96. A tap connects that Mac and opens its tools on that tab. Last activity = the last opened chat or terminal (id, host, title), valid 3 days, only for a still paired Mac, cleared when that chat or terminal closes; its tab (chat to Agents, terminal to Terminals) shows the title (caption2, muted, 1 line) and a 9 dp blue dot, label "Resume %s", and reopens exactly that item. Disabled while another Mac's session is busy.
- iOS: `Connection/HostPickerView+Shortcuts.swift`, `Session/SessionModel+LastActivity.swift`, `PeeringKit/Sources/PeeringKit/LastActivity.swift`.
- Android: new `core/session/.../history/LastActivity.kt`, `A/feature/connect/MacShortcuts.kt`, save where chats and terminals open. Opening a tools tab uses the session screen's existing tools navigation (`A/ui/nav/SessionRoutes.kt`); if the agents or terminal area is being changed by another plan, only call its entry point.
- Tests: freshness boundary; forgotten host hides it; clear only matching id; kind to tab.
- Done: tests green; shortcut lands on the tab.

### 13. [x] First pairing and security cards
- Behaviour: first pairing card (wifi tile): "First connection"; "Start with Peering on your Mac: install it from getpeering.app/download and open it."; button "Get Peering for Mac"; then "On the same network, choose your Mac under Your Macs. If it is somewhere else, pair with the device ID from Devices in Peering on the Mac. Someone has to be at the Mac either way: it shows six digits and you enter them here." Security card: "Protect paired Macs", "Ask for %s, or your device passcode, when Peering is opened again.", toggle (authenticate with reason "Protect access to your paired Macs." before turning on; disabled if no screen lock).
- iOS: `+HomeCards.swift:109-178`.
- Android: `A/feature/connect/FirstConnectionCard.kt` (text), `ProtectionCard.kt` (verify text and authentication).
- Done: matches.

### 14. [ ] Notice and failure cards
- Behaviour: one notice is full width; several page horizontally (page width = screen minus 32, spacing 10). Failure card: warning tile, title, message, 28 dp close. Extra button "Take over" when another device is connected, "Search nearby" after a relay failure. Titles and messages exactly as `HostPickerView+Failure.swift:21-72` ("This Mac is in use", "Could not connect", "No Mac answered", "Mac is not available", "Mac identity changed", "Wrong Mac", "Update this device's app" with "Google Play", "Update Peering on the Mac", "Remote connection unavailable"). Also identity failure card and "Your paired Macs could not be read" card with reset and Dismiss (`+HomeRows.swift:164-199`).
- iOS: `+Notices.swift`, `+Failure.swift`.
- Android: `A/feature/connect/FailureCard.kt`, `ConnectUiState.kt` (`ConnectMessage`), `ConnectPresenter.kt`; map `core/session/.../controller/ConnectFailureKind.kt`. "Take over": find the iOS action in `+Failure.swift:74-118`; if the Android wire lacks what it needs, report it.
- Tests: failure kind and route to title, message and button.
- Done: tests green.

### 15. [x] Connect tour (coach marks)
- Behaviour: once, after sections are visible: two steps: "First connection" / "Both ends run Peering. This card has the Mac download and what pairing asks for." on the first pairing card (skipped if absent) and "Your Macs" / "Paired Macs and new ones on this network, the ready ones first. Tap one to connect." Dim black-backdrop 84% with rounded hole (inset -6, radius 18, 2 dp white ring), card with title, "%d of %d", detail, next and skip; tapping the dim advances. Layout rules in `TourCoach.swift`. Seen flag per tour; Settings "Show tips again" resets all.
- iOS: `Onboarding/TourCoach.swift`, `TourOverlay.swift`, `PeeringKit/Sources/PeeringKit/Tour.swift:36-83`.
- Android: check `A` for an existing coach mark component first; else new `A/ui/kit/TourCoach.kt` plus a seen store. Only the connect tour here; other tours belong to their screens' plans.
- Tests: tour queue and seen flags.
- Done: shows once, resets from Settings.

---

## Pairing and Add a Mac

### 16. [x] First connection screen and Add a Mac
- Behaviour: same screen full screen on first run and as a sheet from "+". Header: sheet "Add a Mac" (display large title), else "Connect your first Mac" (display 32, tracking -1) or "Paired with “%s”"; subtitle "Peering needs a small app running on your Mac. It takes a minute, and you only do it once." / "Waiting for the picture to arrive…" / "Opening your Mac…". Five numbered steps: (1) "Install Peering on your Mac": "This is the app that shares the screen. The phone only shows it and sends your input back." plus link `getpeering.app/download` (48 dp, external arrow) and copy button (check for 2 s; labels "Copy the download address" / "Address copied"); (2) "Open it, on the same Wi-Fi": "Keep the Mac awake and on the network this phone is on."; (3) "Choose your Mac": "Looking for your Mac…", rows min 56 dp with 46 dp thumbnail, name, "Tap to connect", chevron; failure message; "Connecting to “%s”…"; "Connected to “%s”. It is showing six digits."; alternatives (44 dp): "Scan QR code", "Enter address", "On another network? Use its device ID"; (4) "Enter the code" (cells / "Code entered."); (5) "Approve on your Mac" / "Securing the pairing".
  - Ticks: when a Mac is found wait 700 ms tick step 1, 450 ms tick step 2 (0 delay with animations off), selection haptic; any non idle state shows both ticked. Current step: choosing: ticked>=2 ? 3 : 1; connecting 3; code 4; approving/connected 5. In the sheet, already paired Macs are excluded from the list.
  - Entrance: each piece fades with 16 dp offset, staggered 60 ms. Spacing 22 (sheet) / 28; top padding 4 / 48. Portrait column max 460, sides 22, bottom 24, footer pinned. Compact height (landscape): header and footer column max 300, steps scroll max 460, spacing 24, auto scroll to current step.
  - In the sheet step content sits in a filled box white 7%, radius 24, padding 14, without row surfaces.
  - Footer: AI setup link when idle (item 35); "I'll do this later" (idle, not in sheet) / "Cancel pairing" (hidden in sheet). Sheet: cancel in top bar; cannot be swiped away while connecting, handshaking or confirming; cancel answers no to a pending confirmation, or disconnects a pairing; closes itself when the session is ready.
  - Scanner title "Scan your Mac"; wrong code "That is not a Mac's code. Scan the QR code in the sidebar of the Peering app on your Mac."
- iOS: `Onboarding/FirstConnectionScreen.swift:6-284`, `+Pieces.swift:6-150`, `AddMacSheet.swift`, `Connection/PairingLayout.swift`, `App/ContentView.swift:16-30`.
- Android: `A/feature/connect/FirstConnectionScreen.kt`, `FirstConnectionSteps.kt`, `FirstConnectionPairing.kt`, `FirstConnectionRoute.kt`; new `AddMacSheet.kt`; `A/ui/ConnectFlow.kt`.
- Tests: step state function for each phase; found list excludes paired in sheet; cancel action per phase.
- Done: first run and "+" both pair on emulator against a Mac.

### 17. [x] Pairing prompt, code entry, code expiry countdown
- Behaviour: pairing started from the list is a non dismissable overlay: title "Pair with “%s”" (display 30), steps "Mac found", "Enter the code", "Approve on your Mac", "Connected" ("Peering opens as soon as the Mac approves."), "Cancel pairing". Code entry: "Peering on “%s” is showing six digits."; 6 cells, spacing 8, height 60, mono 28 semibold, radius 14, border 1.5 blue/danger; tapping a filled cell retypes from it; paste replaces all; wrong code shakes (0.4 s, 9 dp, 2 cycles) with error haptic; auto check at 6 digits; keyboard after 450 ms; "Scan QR code instead" (scanner "Scan your Mac", wrong code "That is not a pairing code. Point the camera at the code shown on your Mac."); ignore a pairing link older than 60 s.
  - Countdown (new): deadline = waiting start + 180 s; after the code is entered deadline = min(deadline, now + 120 s); row: timer icon + "The code expires in %s" (m:ss, monospaced digits, footnote muted); hidden once passed. Approve detail: scanned "Finishing a secure pairing with “%s”." else "Click Approve on “%s”. It is asking whether you entered the code." plus spinner.
- iOS: `Connection/PairingPrompt.swift`, `PairingCodeEntry.swift`, `PairingCountdown.swift`, `PeeringKit/Sources/PeeringKit/PairingGate.swift:16`, `RemoteCore/Sources/RemoteCore/ClientState.swift:38`.
- Android: `A/feature/pairing/PairingCodeContent.kt`, `PairingCodeCells.kt`, `PairingCodePresenter.kt`.
- Tests: deadline arithmetic with a fake clock; hidden after expiry.
- Done: countdown visible during pairing.

### 18. [x] Do not give up a redial while the code is on screen
- Behaviour: the 90 s reconnect window is not applied while the session is awaiting the pairing code (confirming phase). Also verify Android delays against iOS: redial [1,2,5,10,20] s, resume [0.25,0.75,2,4,7,10,15,20] s, window 90 s.
- iOS: `PeeringKit/Sources/PeeringKit/ReconnectWindow.swift`, `Session/MacSession+Resume.swift:25-31`, `Session/SessionModel+Reconnecting.swift`.
- Android: `core/session/.../controller/ReconnectSupervisor.kt`, `SessionRecovery.kt`.
- Tests: session level test with the scripted Mac: a redial that reaches pairing stays open past 90 s; without pairing it gives up.
- Done: test green (or note that Android already behaves so, with that test).

### 19. [x] Remote pairing sheet and first pairing celebration
- Behaviour: sheet (about 470 dp): 60 dp globe circle, "Pair from Another Network", field "Paste or type the device ID" (mono 15, 1 to 3 lines), "Paste" and "Scan code", footer "The ID is on the Mac's Devices screen. Someone has to be at the Mac: it shows six digits to type here.", warnings (refusal text; "Remote access is turned off in Settings. Turn it on to reach a Mac from another network."; "Disconnect from your current Mac first, then pair this one."), button "Pair". After a first pairing the guide stays with "Paired with “%s”" for 1.7 s, then waits for the first picture up to 4 s (50 ms poll) and closes.
- iOS: `Connection/RemotePairingSheet.swift`, `App/ContentView.swift:238-272`.
- Android: `A/feature/pairing/HostIdEntrySheet.kt`, `A/ui/ConnectFlow.kt`.
- Tests: celebration timing with fake clock; warnings per state.
- Done: matches.

---

## Connecting and reconnecting

### 20. [x] Connecting stage geometry
- Behaviour: background = blurred wallpaper + black 45%; drawn Mac centred; display height = min(width*0.84/aspect, halfRoom*2/1.12); text block top 200, bottom 250, bottom inset 32 (Android has 150/200/24). Compact height (landscape): display = min(width*0.44/aspect, height*0.72/1.12), Mac centre at x 0.25 of width, text beside it. Screen dim 0.25 default, 0.3 while running, 0 when finishing. No wallpaper: the progress mark alone, centred.
- iOS: `Remote/ConnectingStage.swift:4-92`.
- Android: `A/feature/stage/MacStage.kt`, `MacStageLayout.kt`.
- Tests: layout function for a portrait and a landscape size.
- Done: tests green; landscape looks right.

### 21. [x] Progress ring and sequence content
- Behaviour: mark diameter 58: track white 16%, width max(2.5, d*0.055); arc length 0.12+0.38*fraction (item 3), one turn 1.15 s, length breathing 44% to 100% over 0.8 turn, reversing; laptop icon d*0.36 white 85%; on completion blue fill scales 0.5 to 1 and ring closes (0.32 s ease out, delay 0.06), check draws (0.24 s, delay 0.24), white, d*0.3 by d*0.22. Arc phase derives from a shared clock so two marks agree. Failure mark 52 already matches.
  - Below: title = Mac name or "Your Mac"; detail = slow text "Still trying. The Mac has not answered yet."; the three step list; "Disconnect" button (invisible while finishing, absent on failure). Failure: card radius 22, warning icon in caution colour, padding 16, button capsule 44 dp, horizontal padding 28, "Dismiss". Finish: white flash 35% (0.1 s ease out after 0.3 s, fades 0.35 s after 0.4 s), total 0.85 s.
- iOS: `Remote/ConnectProgressMark.swift`, `ConnectingSequence.swift:7-131`, `App/ConnectingView.swift`.
- Android: new `A/feature/stage/ConnectProgressMark.kt`; rewrite `ConnectingSequence.kt`; delete `MacLoader.kt` if unused; `ConnectingCover.kt` (captions replaced by the step list; map states to stage: connecting 0, handshaking 1, ready 2, picture 3).
- Tests: state to stage mapping.
- Done: matches iOS preview.

### 22. [x] When the connecting screen shows and leaves
- Behaviour: connecting phase = dialling and not ready, or ready without a first picture (unless the mode is workspace or agents), or connecting/handshaking. Do not show over the pairing guide, the Add a Mac sheet, or a session being put back. Minimum 1.5 s; after success wait up to 3 s for the picture, finish 0.85 s, fade 0.34 s cubic(0.4,0,0.2,1). Failure stays on screen until dismissed. Cancel disconnects. Without an origin it fades in 0.12 s. Wallpaper that loads late fades in 0.25 s.
- iOS: `App/ContentView.swift:70-95, 238-249`, `ContentView+Connecting.swift:10-213`, `Session/ConnectingCover.swift`.
- Android: `A/feature/stage/ConnectingCover.kt`, `ConnectingCoverHost.kt`, `A/ui/nav/RemoteWithCover.kt`.
- Tests: extend the existing cover tests for the suppression cases and the picture wait.
- Done: tests green.

### 23. [x] Card to screen transition
- Behaviour: from the tapped card bounds, the card grows to full screen with a spring (duration 0.5 s, bounce 0.1, Compose damping about 0.9); corner 26 in the card, 48 in transit, 0 when settled; the card face (name, "Connecting…", online dot, footer 56, without the Mac) fades from 1 to 0; the Mac flies from its thumbnail bounds to the stage position. On dismiss or cancel (not on success) it reverses into the card in 0.45 s. With animations disabled: fade only, 0.34 s.
- iOS: `App/MacGrowFromCard.swift`, `App/StageArrival.swift`, `ContentView+Connecting.swift:44-158`.
- Android: new `A/feature/stage/MacGrowFromCard.kt`, `ConnectingCoverHost.kt`; `MacCard` reports bounds in window coordinates.
- Tests: none (motion); check with slow animation scale.
- Done: no jump at either end, back gesture reverses.

### 24. [x] Launch and return-from-background cover
- Behaviour: cold start that puts the last Mac back shows the connecting screen with that Mac's wallpaper (held at most 12 s, then the app). Returning after the system closed the session shows the sequence over the session only if not back within 450 ms; do not hide it for dialling gaps shorter than 700 ms; only the first picture of a launch always shows it.
- iOS: `App/ContentView+Connecting.swift:10-43`, `Remote/SessionSurface+Connecting.swift`.
- Android: `A/ui/nav/RemoteWithCover.kt`, `A/ui/wiring/SurfaceReturn.kt`, `ForegroundRetry.kt`. If Android does not resume the last Mac on launch, port that from `Session/SessionModel+Resume.swift:37-60` (gate applies).
- Tests: the show and hide timing rules with virtual time.
- Done: tests green.

### 25. [x] Reconnecting screen
- Behaviour: opaque stage (dim 0.3) with the progress mark (stage: nothing 0, handshake 1, ready/recovered 2, complete on recovered), title "Reconnecting to %s" / "Reconnecting" / "Reconnected", detail = "Trying again in %d s." when the next attempt is 2 s or more away, else last failure, else stage text ("This network stopped reaching the Mac. Moving the session to Relay.", "Waiting for the Mac to answer. What you see may be out of date, so input is held.", "Connecting again over Relay.", "Connecting again on this network.", "Connecting again."); step list (capacity 5, titles in `ReconnectingSteps.swift`, including ", attempt %d" when current and attempt > 1); buttons side by side spacing 10: Disconnect, and "Retry now" (blue, 46 dp) only when retry is offered; buttons invisible when recovered. Blocks all touches. Keep existing 450 ms show and 1.1 s finish hold unless iOS differs.
- iOS: `Remote/ReconnectingCard.swift`, `ReconnectingSteps.swift`.
- Android: `A/feature/stage/ReconnectingCard.kt`, `ReconnectingSteps.kt`, `ReconnectingOverlay.kt`, `ReconnectCardGate.kt`.
- Tests: detail and retry selection.
- Done: matches.

### 26. [x] "Stream paused" card (missing on Android)
- Behaviour: session ready but no video for 4 s (reset per new connection), and no reconnect card: centred card over dim black 18%, max width 440, height 172, radius 32, padding 18; pause mark, title "Stream paused", detail = video status, "Disconnect" and "Retry now" buttons. Verify the step track and route handoff variants in `SessionNoticeCard.swift` and port only what this use shows.
- iOS: `Remote/SessionNoticeCard.swift`, `Remote/SessionSurface+Picture.swift:8-9, 45-72`.
- Android: new `A/feature/stage/StreamPausedCard.kt`, shown from the session screen; video status from `core/session/.../controller/PictureWatch.kt`.
- Tests: 4 s delay and reset on a new link.
- Done: appears when the Mac window being streamed closes.

---

## Onboarding

### 27. [x] Copy media
Copy, unchanged, with lowercase names.
- Videos from `apple/Peering/Onboarding/Clips/` to `res/raw/`: `Landing1.mp4`, `Landing2.mp4`, `Landing3.mp4`, `StepDesk.mp4`, `StepAgents.mp4`, `StepUnlock.mp4` (about 13 MB total).
- Photos from `apple/Peering/Assets.xcassets/<Name>.imageset/<Name>.jpg` to `res/drawable-nodpi/`: `OnboardingLanding`, `OnboardingLanding2`, `OnboardingLanding3` (1080x1920), `OnboardingCouch`, `OnboardingMac`, `OnboardingDesk` (1350x1800), `OnboardingClipDesk`, `OnboardingClipAgents`, `OnboardingClipUnlock` (1080x1560), `OnboardingTravel`, `PaywallHero` (1640x1536), as `onboarding_landing.jpg`, `onboarding_landing2.jpg`, ..., `onboarding_clip_desk.jpg`, `paywall_hero.jpg`.
- Do not copy `OnboardingAgents`, `OnboardingPrivate`. Delete `res/drawable-nodpi/tour_*.jpg` once unused.
- Done: build passes. Note: the clips and photos show an iPhone and say Face ID; reuse them as is (decision to reshoot belongs to the user).

### 28. [x] Video player
- Behaviour: muted, never takes audio focus, plays once, crop to fill. Clip pages: starts 1200 ms after the page arrives, rewinds 1 s after leaving, after the end fades out (0.2 s delay, 0.6 s) to the poster and shows "Play again" (44 dp circle black 55%, bottom start, 18 dp). Pauses when the app is backgrounded. With animations disabled show the poster only.
- iOS: `Onboarding/ClipReel.swift`, `StepClip.swift`.
- Android: new `A/feature/onboarding/ClipPlayer.kt` using platform `MediaPlayer` on a `TextureView` (no new dependency).
- Tests: start/rewind state machine.
- Done: plays on emulator without black flash.

### 29. [x] Landing page
- Behaviour: full screen reel of 3 posters with clips (9:16 fit to width, held to top), auto advance near each clip's end with 0.9 s cross dissolve, swipe dissolves with 0.14 parallax and scale up to 1.28; dots 7 dp, current 30 wide filling with clip progress; gradient clear at 0.52, backdrop 80% at 0.71, 82% below; "Your Mac, from anywhere." display 44 tracking -1.7; "See your screen, tap it, type on it." title3 white 75%; full width "See how it works"; max 460, sides 24, bottom 18; lines rise 26 dp, 0.7 s cubic(0.22,1,0.36,1), delays 0.15/0.3/0.45 s.
- iOS: `Onboarding/OnboardingLandingPage.swift`, `LandingReel.swift`.
- Android: rewrite `A/feature/onboarding/WelcomeLanding.kt`, `WelcomeHero.kt`.
- Done: matches.

### 30. [x] Tour pages
- Behaviour: landing, then 6 pages, then paywall page. No Skip button (remove). Progress capsules 3 dp high, spacing 5, white 95/35%, padding 22, top 10, count 7, hidden on landing. Floating "Next" (last: "Get started") bottom 18 (content keeps 82), hidden on landing and paywall: white capsule, black headline, sides 30, min 220x56, arrow nudges 5 dp over 0.7 s, blue 9% glint every 2.7 s, press 0.95, light haptic. Page: photo fills with bottom corners 36, text block fixed 196 dp (360 for the Mac page), sides 22, spacing 18, max 560; title display 32 tracking -1.1 typed in (16 ms per letter, 12 letter fading tail); body after 450 ms at 72%. Chips over the photo: footnote semibold, blue icon, padding 14/11, alternating left and right, top 96, bottom 22, appear 0.35+0.18*i s, float -4..3 dp over 2.4+0.5*i s. Parallax: scale up to 1.25 with offset -0.6 of travel; page turn scale 0.82, rotationY 30 degrees, alpha 0.5. Animations disabled: no motion, no clips.
  - Pages (title, body, chips, media): copy exactly from `OnboardingStep.swift:11-80`: 0 OnboardingCouch "Your Mac. Wherever you are."; 1 StepDesk "Your Mac, in your hands"; 2 StepAgents "Agents and terminals, too"; 3 StepUnlock "Unlock it with Face ID" (Android wording "Unlock it with your fingerprint"); 4 OnboardingTravel "Pair once with six digits"; 5 OnboardingMac "Add Peering to your Mac" with numbered blue 30 dp steps "On your Mac, open" + download link, "Open Peering there, on the same Wi-Fi", "Choose your Mac here", button "Send the link to my Mac" (share sheet), expandable "Why a download?".
  - Paywall page appears when a purchase is required or not yet known: item 7 with reason Trial inside the tour (hero bottom corners 36, title offset 18); debug builds add "Skip (debug)". Finishing goes to item 16.
- iOS: `Onboarding/OnboardingFlow.swift:5-134`, `OnboardingPhotoPage.swift`, `OnboardingChips.swift`, `OnboardingButton.swift`, `StreamingText.swift`, `OnboardingMacSteps.swift`, `View+PageParallax.swift`.
- Android: rewrite `A/feature/onboarding/OnboardingStep.kt`, `TourScreen.kt`, `TourPage.kt`, `TourStage.kt`, `OnboardingPresenter.kt`, `OnboardingRoute.kt`; delete `TailscalePicture.kt`, `NotificationBanner.kt`, `PlansHero.kt`, `PlansSection.kt`, `PlansAction.kt`, `PlanCard.kt`, `PlanOfferCards.kt` when unused (keep `FaqScreen.kt` until item 9 is decided). Check that a notification permission request removed with the old tour still happens where iOS asks (grep `requestAuthorization` in `Peering/`).
- Tests: page count and paywall inclusion; navigation; finish marks first run.
- Done: full tour on emulator.

### 31. [x] Replay introduction
- Behaviour: iOS offers "Show introduction again" in debug builds only. Make Android's row debug only.
- iOS: `Settings/SettingsTab+More.swift:56-113`.
- Android: `A/feature/settings/SettingsDeviceCards.kt` / `MoreCard`.
- Done: absent in release.

---

## Settings

### 32. [x] Structure and removals
- Behaviour: large title "Settings", section spacing 30, sides 18, top 4, bottom 36. Order: This device, Session controls, Mac host, Remote access, Security and privacy, Picture in Picture, Notifications, Trusted Macs (if any), damaged pairings (if needed), Device identity, developer (debug), Help, About. Rows: whole row pressable, min 44 dp, pressed background white 10% radius 12 extending 8 dp. Remove: search field, stream quality card, invite card and presenter, interaction picker, picture fit/fill, keyboard mode picker, computer sound row if `SettingsTab+Interaction.swift` has none (verify), legal search. Keep "keeps session in background" (Android system behaviour, inside Notifications).
- iOS: `Settings/SettingsTab.swift`, `SettingsRowStyle.swift`.
- Android: `A/feature/settings/SettingsRoute.kt` and cards; delete `SettingsSearch.kt`, `InviteCard.kt`, `InvitePresenter.kt`, `StreamQualityCard` (and their wiring and tests only after confirming no other use; stored preferences that still drive behaviour must get the iOS default).
- Tests: update existing settings presenter tests.
- Done: order matches.

### 33. [ ] Device, session controls, remote access, security, notifications, identity
- Behaviour: This device: "Device name", placeholder "Name shown to Macs". Session controls: "Dock" (link to the dock editor; editor itself belongs to the remote session plan), "Ask how to use a Mac on connect", "Pointer speed" (1, 1.5, 2, 2.5, 3 shown "N×"), "Open keyboard for text fields", "Zoom in on text fields", "Suggested actions", "Close panels after selecting", "Show ping", "Show video stats". Remote access: "Allow relay connections"; "Privacy mode" only while connected (footer "Relay connects across networks. Privacy mode dims the Mac's displays without stopping the stream." else "Relay connects across networks."); "Upgrade to Pro" row when not unlimited. Security: "Require %s on open"; analytics toggle: Android has no analytics, omit and report. Picture in Picture: "Float automatically". Notifications: "Terminal needs you" On/Off; "Notify me only for decisions"; "This phone can be reached": Android has no push, omit and report. Trusted Macs with "Forget"; "Paired Macs" reset when damaged. Device identity: "Device ID" (mono, middle ellipsis), "Private key" "P-256 · in Android Keystore" (verify where Android stores it and word truthfully), "Paired Macs" count.
  - For each toggle Android does not implement in the session (pointer speed, suggested actions, show ping, video stats, ask how to use): wire it if the behaviour exists, else port it from the cited iOS property; if that belongs to the session plan, list it in the report and do not show a dead switch.
- iOS: `Settings/SettingsTab+Interaction.swift:9-97`, `+Access.swift:9-133`, `+System.swift`, `Session/SessionModel+Input.swift:9`.
- Android: `A/feature/settings/SettingsDeviceCards.kt`, `SettingsAccountCards.kt`, `DevicePrefs.kt`, `A/ui/wiring/PreferencesDevicePreferences.kt`, `A/ui/SettingsTab.kt`.
- Tests: new prefs persist with iOS defaults (read them from `PreferenceKeys` users); privacy row visibility.
- Done: every row changes behaviour.

### 34. [x] Mac host section and host settings protocol (missing on Android)
Wire and session part done (`changeHostSettings`, `refreshHostSettings`, `SessionUiState.hostSettings`). Reports are not readable over QUIC yet, see work.md W1. Card UI open.
- Wire: message kind `HostSettings(0x2F)`, JSON `HostSettings`; `ClientHello.readsHostSettings` (true only when handled); `ServerHello.acceptsHostSettings`; `RemoteCommand.setHostSettings` sent only if the Mac set that flag. Fields: see `RemoteCore/Sources/RemoteCore/HostSettings.swift`. A patch sends only changed fields. On every ready (reconnect included) send stream choices: `captureResolution="full"` plus stored frame rate, codec, screen scale when set. Apply the patch locally at once except lid close; the Mac's reply corrects. Sending an empty patch refreshes the state.
- UI: footer connected "Resolution, frame rate and screen size are yours: the Mac uses them while you are connected and goes back to its own afterwards. The rest change the Mac itself." else "Connect to a Mac to change its power settings. Your own stream choices are kept and sent when you connect." Rows: "Frame rate" 30/60 fps (default 60), "Video codec" HEVC/H.264 (default HEVC), "Mac screen size" (Normal / +N, slider, steps = screenScaleSteps or 4). Power rows (alpha 0.5, disabled unless connected and supported): "Keep Mac awake", "Also keep awake on battery", "Keep awake only on a schedule" with "From" (8) and "Until" (20) HH:00, "Keep running with the lid closed" (disabled unless rule installed or already on; caption "Turn this on once at the Mac first. It asks for a password there that cannot be typed from here."), "Daily wake" value or "Off, set at the Mac".
- iOS: `Settings/SettingsTab+MacHost.swift`, `Session/SessionModel+HostSettings.swift`, `PeeringKit/Sources/PeeringKit/PhoneStreamChoices.swift`, `RemoteCore/Sources/RemoteCore/{ServerHello.swift:44, RemoteCommand.swift:141, Framing.swift:111, Handshake.swift}`.
- Android: `core/wire/.../Framing.kt`, `Handshake.kt`, `RemoteCommand.kt`, `RemoteCommandCodec.kt`, new `HostSettings.kt`; `core/session/.../connection/{ClientConfig,HandshakeFrames}.kt`, `controller/{FrameRouter,SessionPorts,LinkRunner}.kt`; new `A/feature/settings/MacHostCard.kt`. An in-session screen size slider (`Remote/SessionSurface+ScreenScale.swift`) belongs to the session plan.
- Tests: codec round trip against JSON produced by the Swift types; no command without the capability; choices sent on each ready; session level test with the scripted Mac.
- Done: changing frame rate reaches a real Mac.

### 35. [x] Help, AI setup, export and clear logs
- Behaviour: Help rows: "Set up with your AI" (copies the prompt, shows "Copied" 1.6 s; prompt from `Settings/AISetup.swift` with "phone" for "iPhone"), "Show tips again", "Report an issue" (mail to support@getpeering.app, subject "Peering issue", body "What happened:\n\n\nWhat I expected:\n\n\nPeering %s (%s)\n%s", attaches diagnostics.txt), "Export logs" (spinner; "Could not write the file"; share sheet), "Clear logs" ("Cleared"). Remove "Copy diagnostics".
  - Logs: the app's own log lines are archived while it runs, max 4,000,000 bytes, drained every 20 s, on background and before export; export file `Peering-logs-<yyyy-MM-ddTHH-mm-ss>.txt` = diagnostics header, "\n\n--- log ---\n", body. Clear removes the archive. Never log secrets.
  - Diagnostics header lines: copy the list in `App/Diagnostics.swift` (version, device, protocol version, plan, relay allowed, device ID, state, path, picture path, resume ms, datagrams, last failure, paired count, terminals, last 3 sessions, last 3 crashes).
- iOS: `Settings/SettingsTab+More.swift:56-203`, `ExportLogsRow.swift`, `AISetup.swift`, `AISetupLink.swift`, `PeeringKit/Sources/PeeringKit/Diagnostics/DiagnosticLogArchiver.swift`.
- Android: `A/DebugLog.kt` (tee into an archive; keep release redaction), new `A/feature/settings/LogArchive.kt`, `DiagnosticsText.kt`, FileProvider for sharing (add manifest entry if absent).
- Tests: size cap trims oldest, clear, export layout.
- Done: shared file opens and has both parts.

### 36. [x] About
- Behaviour: "Peering for Mac", "Source code on GitHub" (https://github.com/DMQQ/peering), "Privacy policy", "Terms of use" (web URLs), footer "Version %s (%s)".
- iOS: `+More.swift:114-183`, `Store/Legal.swift`.
- Android: `A/feature/settings/SettingsAccountCards.kt`, `LegalPage.kt` (replace in-app legal pages with the two URLs).
- Done: matches.

---

## Home screen widgets

Common style: state #0A84FF, state on dark rgb(0.40,0.65,1.0), danger, quiet white 30%, hairline white 10%, serif display bold tracking -2.5%, row title 14 semibold, detail 12 medium; action = blue capsule min height 32, padding 14, 14 semibold, icon 11 (compact: 30 circle). Glance limits: no blur and no custom font in text; prerender wallpaper scrims into a bitmap, use the system serif. iOS `PeeringWidget/WidgetStyle.swift`, `WidgetParts.swift`. Widget strings and translations from `PeeringWidget/Localizable.xcstrings`. Names and descriptions in the picker: "Your Macs" / "See your Macs and connect to one in a tap."; "Agents" / "See which chat is working, which is waiting on you, and the step it is on."; "Waiting on you" / "The agent chats that are asking for an answer."; "Routines" / "Running and last results of your scheduled agent runs."; "Mac status" / "Shows whether your Macs are connected.". Keep widget receiver class names.

### 37. [x] Widget wallpaper, Mac figure, status model
- Behaviour: per Mac wallpaper JPEG max 720 px written by the app when received (name = host ID, alphanumerics only). Figure: aspect 1.6, bezel max(2, w*0.025), base 1.14w, height max(3, w*0.045), white 78% to 42%. Status: "In use", "Connected", "Locked", "Offline" (grey figure), "Last connected", "Not connected yet", plus relative date.
- iOS: `Shared/WidgetWallpaper.swift`, `PeeringWidget/Macs/MacFigure.swift`, `MacWidgetStatus.swift`, and the `MacWidgetStatus` type in `PeeringKit`.
- Android: `A/widget/{WidgetStore,WidgetCodec,WidgetModels,WidgetPublisher,WidgetParts}.kt`, bitmaps sized for the RemoteViews memory limit.
- Tests: status derivation; codec of new fields tolerates old stored data.
- Done: tests green.

### 38. [x] "Your Macs" widget (replaces Quick Connect content)
- Behaviour: small: wallpaper background (gradient black 10/30/82%), compact action top right, name serif 21 (2 lines), status. Medium: left column 122 with name serif 20, status, "%d waiting on you" (blue) or "%d working", action; Mac figure 150 bottom end. Large: one Mac: figure 250 and hero 26; several: figure 158, hero 24, divider, up to 4 rows (figure 56, name, status, round action). Empty "No Mac yet" / "Pair a Mac in Peering and it appears here." Actions: Open (`peering://connect?id=`), Unlock (`peering://unlock?host=`), Wake (`peering://wake?host=`), Connect.
- iOS: `PeeringWidget/Macs/MacsWidget.swift`, `MacsWidgetView.swift:5-168`, `MacAgentStat.swift`.
- Android: `A/widget/QuickConnectWidget.kt`, `WidgetLink.kt` (add Unlock and Wake, gated by the link nonce; wake sends the packet, unlock connects then opens unlock), `res/xml/*quick_connect*`, preview drawable.
- Tests: link parse and build; action per status.
- Done: all three sizes on emulator.

### 39. [x] Agents and Waiting widgets
- Behaviour: Agents: ambient wallpaper (scale 1.2, black 55%) of the first chat's Mac; small: state tile 38, "+N", title serif 17, detail, plan segments; medium with one chat uses hero (tile 32, agent name 13, folder 11, action "Answer"/"Open", title serif 19 two lines, line, plan max 140), else 2 rows; large 4 rows; header "Agents" with "%d waiting" (blue) / "%d working"; row: 40 tile (agent brand badge plus state glyph hand, exclamation, check, ellipsis), title, line ("Open Peering to refresh" when older than 600 s; activity or "Waiting on you" / "Working"; "Finished"; "Stopped with an error"), plan max 130, "Answer" or chevron; empty "No chats" / "Start one from Mac terminals."; plan text "Step %d of %d · %s" / "%d of %d done". Waiting: header "Nothing waiting" / "%d waiting on you"; empty "Questions from your agents show up here."; rows: 36 tile, title, "mac · folder · time", activity, "Answer"; small: top chat + Answer; medium 2, large 4, "+N".
- iOS: `PeeringWidget/AgentsWidget.swift:7-202`, `AgentHero.swift`, `AgentChatRow.swift`, `ApprovalsWidget.swift`, `WaitingChatRow.swift`, `AgentBrand.swift`, `PlanBar.swift`.
- Android: `A/widget/{AgentsWidget,WaitingWidget,AgentEntries}.kt` (entries need the agent brand).
- Tests: line text rules including stale.
- Done: matches.

### 40. [x] Routines and Mac status widgets
- Behaviour: Routines (medium): 118 lead column (running, else soonest enabled, else first) plus 2 rows; status "Off", "Running", "Failed", "Stopped", "Skipped", "Done", "Not run yet", "Next %s"; empty "None yet" / "Open Agents and add a routine to run an agent while you are away." Mac status (small only): "Connected" / "Not connected" serif 22 with name, or "%s and %d more", or "No Mac paired"; tap `peering://connect`.
- iOS: `PeeringWidget/RoutinesWidget.swift:36-99`, `MacStatusWidget.swift:46-82`.
- Android: `A/widget/{RoutinesWidget,MacStatusWidget}.kt`.
- Tests: lead selection; headline text.
- Done: matches.

---

## Live Activities as ongoing notifications

Notifications keep the system layout. Map: mark = small icon, name = title, state = text, elapsed = chronometer, detail block = expanded text or progress, action = notification action, wallpaper = large icon (omit if unreadable).

### 41. [x] Session notification
- Behaviour: title = Mac name; text: "Waiting for the Mac", "Connected via LAN", "Connected via Relay", "Connected directly", "Connected", "Reconnecting via LAN…", "Reconnecting via Relay…", "Reconnecting directly…", "Reconnecting…", "Connection dropped", "Paused · your Mac is still running", plus " · %d Macs" when more than one. Chronometer from session start. Exactly one detail block: agent ask (mono, 2 lines) else work list (max 2: name or "Coding agent", "Waiting"/"Failed" or detail, "+N more") else plan "Step %d of %d" with step and progress bar. Action "End" (`peering://disconnect` behaviour), or "Restore" when dropped or paused. The notification survives a non deliberate end (paused if the app was backgrounded, else dropped; not ongoing then) and is removed only on deliberate disconnect. Pending or reconnecting goes stale after 45 s (30 s on entering background).
- iOS: `PeeringWidget/SessionLiveActivity.swift:6-122`, `ActivityCard.swift`, `ActivityCardParts.swift`, `ActivityStatusLine.swift`, `ActivityTone.swift`, `Peering/Session/SessionActivity.swift`.
- Android: `A/background/{SessionKeepAliveService,BackgroundCoordinator,BackgroundWiring,LiveSession}.kt`, `core/session/.../notices/` (status model and policy). The notification shows whenever a session is open; the "keep session in background" setting keeps its present meaning for the service.
- Tests: status text per state and path; persistence and removal rules; detail block priority.
- Done: states visible by dropping the emulator network.

### 42. [x] Terminal notification
- Behaviour: title = server name, "Connected" / "Connecting…" plus " · %d shells", chronometer, action "End" or "End all" (ends the shells).
- iOS: `PeeringWidget/TerminalLiveActivity.swift:8-76` and its starter in the app (grep `TerminalLiveActivity` / `SSH` activity in `Peering/`).
- Android: new notification in `A/background/`; first check `A/feature/ssh` for an existing one. Deep link `peering://end-shells`.
- Tests: text and action per shell count.
- Done: appears with an SSH shell open.

### 43. [x] Agent chat notification
- Behaviour: the most important chat (waiting, else busiest, else latest finished): title = chat title, status "Waiting on you" / activity / "Working" / "Finished" / "Stopped with an error" plus " · +%d more"; action "Review" (waiting) or "Open"; ask = activity without the "Waiting to " prefix, capitalised; plan shown unless waiting. Existing Allow/Deny approval notices stay.
- iOS: `PeeringWidget/AgentChatLiveActivity.swift:8-122`.
- Android: `A/background/AgentProgressNotification.kt`, `core/session/.../notices/AgentProgress`.
- Tests: chat selection, text, prefix stripping.
- Done: matches.

---

## Open points for the user

1. Remove the Android Sessions and FAQ tabs (item 9)? Recommended yes.
2. Play Console: subscription with a free week offer and the lifetime product must be created by the owner; until then only the debug override can pass the gate.
3. Onboarding clips and photos show an iPhone and Face ID; reuse (default here) or new Android captures.
4. No analytics and no push on Android: rows omitted (item 33).
